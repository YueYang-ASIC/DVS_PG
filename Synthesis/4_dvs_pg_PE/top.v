`timescale 1ns / 1ps

module top #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 4,
    parameter kernel_size   = 3,
    parameter act_size      = 9,
    parameter NOUT          = act_size - kernel_size + 1,
    parameter W_READ_ADDR   = 0,
    parameter A_READ_ADDR   = kernel_size,
    parameter PSUM_ADDR     = kernel_size + act_size,
    parameter I_W           = 4,
    parameter J_W           = 4,
    parameter ARRAY_COLS    = 7
)(
    input  clk,
    input  rst_n,

    input  [I_W-1:0] pe_i,
    input  [J_W-1:0] pe_j,

    input  signed [DATA_BITWIDTH-1:0] act_in,
    input  signed [DATA_BITWIDTH-1:0] filt_in,
    input                             load_en_wght,
    input                             load_en_act,
    input                             start,

    output signed [NOUT*DATA_BITWIDTH-1:0] pe_out,
    output                                 compute_done,
    output                                 load_done,

    // Power ports: switched rail VDD_INT, the three DVS rails, and ground.
    (* DONT_TOUCH="true" *) inout VDD_INT, 
 (* DONT_TOUCH="true" *) inout VDD_HI,
    (* DONT_TOUCH="true" *) inout VDD_ME, 
 (* DONT_TOUCH="true" *) inout VDD_LO,
    (* DONT_TOUCH="true" *) inout VSS, 
    // Supply select from the control unit, {pe_hi_en, pe_med_en}:
    //   00 -> VDD_LO, 10 -> VDD_HI, 01 -> VDD_MED, 11 -> off (power gated)
    input pe_hi_en,
    input pe_med_en,

    // Header SLEEP controls (1 = header off) and isolation enable. They are ports
    // so that the UPF -control_port names exist in PE.vg.
    output sleep_hi,   // HEADER_HI  SLEEP: 0 when {pe_hi_en=1, pe_med_en=0}
    output sleep_med,  // HEADER_MED SLEEP: 0 when {pe_hi_en=0, pe_med_en=1}
    output sleep_lo,   // HEADER_LO  SLEEP: 0 when {pe_hi_en=0, pe_med_en=0}
    output iso_en      // ISO_FENCE0 EN:    1 when {pe_hi_en=1, pe_med_en=1} = OFF
);

    // Exactly one header is on for each {pe_hi_en, pe_med_en} value; all are off for 11.
    assign sleep_hi  = ~pe_hi_en |  pe_med_en;  // 0 only when {10}
    assign sleep_med =  pe_hi_en | ~pe_med_en;  // 0 only when {01}
    assign sleep_lo  =  pe_hi_en |  pe_med_en;  // 0 only when {00}
    // iso_en clamps the PE outputs while the PE is off. Its inputs are always-on.
    assign iso_en  =  pe_hi_en &  pe_med_en;  // 1 only when {11} = OFF

    // SPad <-> pe_ctrl wires
    wire                             read_en_w;
    wire                             write_en_w;
    wire [ADDR_BITWIDTH-1:0]         r_addr_w;
    wire [ADDR_BITWIDTH-1:0]         w_addr_w;
    wire signed [DATA_BITWIDTH-1:0]  w_data_w;
    wire signed [DATA_BITWIDTH-1:0]  r_data_w;

    // MAC <-> pe_ctrl wires
    wire                             mac_en_w;
    wire signed [DATA_BITWIDTH-1:0]  X_w;
    wire signed [DATA_BITWIDTH-1:0]  W_w;
    wire                             sum_in_zero_w;
    wire signed [DATA_BITWIDTH-1:0]  psum_reg_w;
    wire signed [DATA_BITWIDTH-1:0]  sum_in_w;

    // SPad instance
    SPad #(
        .DATA_BITWIDTH(DATA_BITWIDTH),
        .ADDR_BITWIDTH(ADDR_BITWIDTH)
    ) spad_pe (
        .clk      (clk),
        .rst_n    (rst_n),
        .read_req (read_en_w),
        .write_en (write_en_w),
        .r_addr   (r_addr_w),
        .w_addr   (w_addr_w),
        .w_data   (w_data_w),
        .r_data   (r_data_w)
    );

    // MAC instance
    MAC #(
        .IN_BITWIDTH (DATA_BITWIDTH),
        .OUT_BITWIDTH(DATA_BITWIDTH)
    ) mac_0 (
        .a_in  (X_w),
        .w_in  (W_w),
        .sum_in(sum_in_w),
        .en    (mac_en_w),
        .clk   (clk),
        .rst_n (rst_n),
        .out   (psum_reg_w)
    );

    // sum_in mux: selects 0 (fresh accumulation) or psum_reg (accumulate)
    mux2 #(
        .WIDTH(DATA_BITWIDTH)
    ) mux2_sum_in (
        .a_in (psum_reg_w),
        .b_in ({DATA_BITWIDTH{1'b0}}),
        .sel  (sum_in_zero_w),
        .out  (sum_in_w)
    );

    // PE controller FSM
    pe_ctrl #(
        .DATA_BITWIDTH(DATA_BITWIDTH),
        .ADDR_BITWIDTH(ADDR_BITWIDTH),
        .kernel_size  (kernel_size),
        .act_size     (act_size),
        .NOUT         (NOUT),
        .W_READ_ADDR  (W_READ_ADDR),
        .A_READ_ADDR  (A_READ_ADDR),
        .PSUM_ADDR    (PSUM_ADDR)
    ) pe_ctrl_inst (
        .clk          (clk),
        .rst_n        (rst_n),
        // from cluster
        .act_in       (act_in),
        .filt_in      (filt_in),
        .load_en_wght (load_en_wght),
        .load_en_act  (load_en_act),
        .start        (start),
        // feedback from datapath
        .r_data       (r_data_w),
        .psum_reg     (psum_reg_w),
        // -> SPad
        .read_en      (read_en_w),
        .write_en     (write_en_w),
        .r_addr       (r_addr_w),
        .w_addr       (w_addr_w),
        .w_data       (w_data_w),
        // -> MAC
        .mac_en       (mac_en_w),
        .X            (X_w),
        .W            (W_w),
        .sum_in_zero  (sum_in_zero_w),
        // -> PE_RS outputs
        .pe_out       (pe_out),
        .compute_done (compute_done),
        .load_done    (load_done)
    );

endmodule
