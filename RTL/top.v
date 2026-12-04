`timescale 1ns / 1ps
 
module top #(
    parameter DATA_BITWIDTH     = 16,
    parameter kernel_size       = 3,
    parameter act_size          = 9,
    parameter NOUT              = act_size - kernel_size + 1,
    parameter I_W               = 4,
    parameter J_W               = 4,
    parameter D_W               = J_W + I_W,
    parameter W_COL_BITWIDTH    = J_W,
    parameter DIAG_SEL_BITWIDTH = D_W + 1,
    parameter W_ELEM_BITWIDTH   = $clog2(kernel_size + 1),
    parameter A_ELEM_BITWIDTH   = $clog2(act_size + 1),
    parameter IFM_H             = 16,
    parameter IFM_W             = 16,
    parameter IACT_ADDR_W       = $clog2(IFM_H * IFM_W + 1) - 1,
    parameter WGHT_ADDR_W       = $clog2(kernel_size * kernel_size + 1),
    parameter PSUM_ADDR_W       = $clog2(((IFM_H - kernel_size + NOUT) / NOUT) * NOUT
                                         * ((IFM_W - kernel_size + 7) / 7) + 1),
    // Rail-settling stall
    parameter VOLT_STALL           = 8,   // cycles; ~14 ns at 555 MHz
    // Rail thresholds on nz_count (range 0..21)
    parameter HI_THRESH            = 10,  // nz_count > HI_THRESH  -> VDD_HI
    parameter LO_THRESH            = 5    // nz_count >= LO_THRESH -> VDD_MED, below -> VDD_LO
)(
    input  clk,
    input  rst_n,
    input  start_ext,
    output read_done,
    output cluster_compute_done,

    // GLB psum readback
    input                                        read_req_psum,
    input      [PSUM_ADDR_W-1:0]                raddr_psum,
    output wire signed [NOUT*DATA_BITWIDTH-1:0]  psum_from_glb,

    // External GLB write ports (loaded before start)
    input                                        we_iact_ext,
    input      [IACT_ADDR_W-1:0]                waddr_iact_ext,
    input  signed [DATA_BITWIDTH-1:0]            wdata_iact_ext,

    input                                        we_wght_ext,
    input      [WGHT_ADDR_W-1:0]                waddr_wght_ext,
    input  signed [DATA_BITWIDTH-1:0]            wdata_wght_ext,

    // Header SLEEP and isolation-enable controls decoded inside each PE_RS.
    // Bit n = i*7+j for the PE at row i, column j.
    output [48:0]                                sleep_hi_bus,
    output [48:0]                                sleep_med_bus,
    output [48:0]                                sleep_lo_bus,
    output [48:0]                                iso_en_bus
);

    localparam SPAD_DEPTH = kernel_size + act_size;   // kernel row + activation row
    localparam SPAD_ADDR_W = $clog2(SPAD_DEPTH);

    // ctrl -> cluster
    wire                                    load_wght_w;
    wire                                    load_act_w;
    wire                                    start_to_cluster_w;
    wire [W_COL_BITWIDTH-1:0]               w_col_sel_w;
    wire [DIAG_SEL_BITWIDTH-1:0]            a_diag_sel_w;
    wire [3:0]                              row_select_w;

    // ctrl -> GLB
    wire                                    read_req_iact_w;
    wire                                    read_req_wght_w;
    wire [IACT_ADDR_W-1:0]                  raddr_iact_w;
    wire [WGHT_ADDR_W-1:0]                  raddr_wght_w;
    wire                                    we_psum_w;
    wire [PSUM_ADDR_W-1:0]                  waddr_psum_w;
    wire signed [NOUT*DATA_BITWIDTH-1:0]    wdata_psum_w;

    // GLB -> cluster, also snooped by ctrl for utilization tracking
    wire signed [DATA_BITWIDTH-1:0]         act_data_w;
    wire signed [DATA_BITWIDTH-1:0]         wght_data_w;

    // cluster -> ctrl
    wire signed [NOUT*DATA_BITWIDTH-1:0]    psum_out_w;

    // Per-PE rail select and pass power-gate request (ctrl -> cluster)
    wire [48:0] pe_hi_en_w;
    wire [48:0] pe_med_en_w;
    wire [48:0] pe_pg_en_w;

    GLB_simple #(
        .DATA_BITWIDTH(DATA_BITWIDTH),
        .IACT_ADDR_W  (IACT_ADDR_W),
        .WGHT_ADDR_W  (WGHT_ADDR_W),
        .PSUM_ADDR_W  (PSUM_ADDR_W),
        .kernel_size  (kernel_size),
        .act_size     (act_size),
        .NOUT         (NOUT)
    ) GLB_SRAM (
        .clk           (clk),
        .rst_n         (rst_n),
        // iact
        .we_iact       (we_iact_ext),
        .waddr_iact    (waddr_iact_ext),
        .wdata_iact    (wdata_iact_ext),
        .read_req_iact (read_req_iact_w),
        .raddr_iact    (raddr_iact_w),
        .rdata_iact    (act_data_w),
        // wght
        .we_wght       (we_wght_ext),
        .waddr_wght    (waddr_wght_ext),
        .wdata_wght    (wdata_wght_ext),
        .read_req_wght (read_req_wght_w),
        .raddr_wght    (raddr_wght_w),
        .rdata_wght    (wght_data_w),
        // psum
        .we_psum       (we_psum_w),
        .waddr_psum    (waddr_psum_w),
        .wdata_psum    (wdata_psum_w),
        .read_req_psum (read_req_psum),
        .raddr_psum    (raddr_psum),
        .rdata_psum    (psum_from_glb)
    );

    control_unit #(
        .DATA_BITWIDTH    (DATA_BITWIDTH),
        .kernel_size      (kernel_size),
        .act_size         (act_size),
        .NOUT             (NOUT),
        .I_W              (I_W),
        .J_W              (J_W),
        .D_W              (D_W),
        .W_COL_BITWIDTH   (W_COL_BITWIDTH),
        .DIAG_SEL_BITWIDTH(DIAG_SEL_BITWIDTH),
        .W_ELEM_BITWIDTH  (W_ELEM_BITWIDTH),
        .A_ELEM_BITWIDTH  (A_ELEM_BITWIDTH),
        .IFM_H            (IFM_H),
        .IFM_W            (IFM_W),
        .IACT_ADDR_W      (IACT_ADDR_W),
        .WGHT_ADDR_W      (WGHT_ADDR_W),
        .PSUM_ADDR_W      (PSUM_ADDR_W),
        .ROW_SEL_W        (4),
        .VOLT_STALL       (VOLT_STALL),
        .HI_THRESH        (HI_THRESH),
        .LO_THRESH        (LO_THRESH)
    ) ctrl (
        .clk                  (clk),
        .rst_n                (rst_n),
        .start_ext            (start_ext),
        .cluster_compute_done (cluster_compute_done),
        .psum_out             (psum_out_w),
        // to cluster
        .load_wght            (load_wght_w),
        .load_act             (load_act_w),
        .start_to_cluster     (start_to_cluster_w),
        .w_col_sel            (w_col_sel_w),
        .a_diag_sel           (a_diag_sel_w),
        .row_select           (row_select_w),
        // to GLB
        .read_req_iact        (read_req_iact_w),
        .read_req_wght        (read_req_wght_w),
        .raddr_iact           (raddr_iact_w),
        .raddr_wght           (raddr_wght_w),
        .we_psum              (we_psum_w),
        .waddr_psum           (waddr_psum_w),
        .wdata_psum           (wdata_psum_w),
        // GLB read data, snooped for utilization tracking
        .act_data_in          (act_data_w),
        .wght_data_in         (wght_data_w),
        // to top
        .read_done            (read_done),
        .pe_hi_en             (pe_hi_en_w),
        .pe_med_en            (pe_med_en_w),
        .pe_pg_en             (pe_pg_en_w)
    );

    PE_RS_Cluster_multicast #(
        .DATA_BITWIDTH(DATA_BITWIDTH),
        .ADDR_BITWIDTH(SPAD_ADDR_W),
        .kernel_size  (kernel_size),
        .act_size     (act_size),
        .I_W          (I_W),
        .J_W          (J_W)
    ) cluster (
        .clk                  (clk),
        .rst_n                (rst_n),
        .start                (start_to_cluster_w),
        .act_in               (act_data_w),
        .wght_in              (wght_data_w),
        .load_act             (load_act_w),
        .load_wght            (load_wght_w),
        .w_col_sel            (w_col_sel_w),
        .a_diag_sel           (a_diag_sel_w),
        .row_select           (row_select_w),
        .psum_out             (psum_out_w),
        .cluster_compute_done (cluster_compute_done),
        // Per-PE rail select
        .pe_hi_en             (pe_hi_en_w),
        .pe_med_en            (pe_med_en_w),
        .pe_pg_en             (pe_pg_en_w),
        .sleep_hi_bus         (sleep_hi_bus),
        .sleep_med_bus        (sleep_med_bus),
        .sleep_lo_bus         (sleep_lo_bus),
        .iso_en_bus           (iso_en_bus)
    );

endmodule
