`timescale 1ns / 1ps

 
module PE_RS #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 4,
    parameter kernel_size   = 3,
    parameter act_size      = 5,
    parameter NOUT          = act_size - kernel_size + 1,
    parameter W_READ_ADDR   = 0,
    parameter A_READ_ADDR   = kernel_size,
    parameter PSUM_ADDR     = kernel_size + act_size,
    parameter I_W           = 4,
    parameter J_W           = 4,
    parameter ARRAY_COLS    = 3
)(
    input  clk,
    input  reset,

    input  [I_W-1:0] pe_i,
    input  [J_W-1:0] pe_j,

    input  signed [DATA_BITWIDTH-1:0] act_in,
    input  signed [DATA_BITWIDTH-1:0] filt_in,
    input                             load_en_wght,
    input                             load_en_act,
    input                             start,

    output signed [NOUT*DATA_BITWIDTH-1:0] pe_out,
    output                                 compute_done,
    output                                 load_done
);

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
        .reset    (reset),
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
        .reset (reset),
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
        .reset        (reset),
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
