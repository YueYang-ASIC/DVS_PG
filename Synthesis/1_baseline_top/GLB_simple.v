`timescale 1ns / 1ps

module GLB_simple #(
    parameter DATA_BITWIDTH = 16,
    // Per-bank address widths (independent sizing for each SRAM bank)
    parameter IACT_ADDR_W   = 6,
    parameter WGHT_ADDR_W   = 6,
    parameter PSUM_ADDR_W   = 6,
    parameter kernel_size   = 3,
    parameter act_size      = 5,
    parameter NOUT          = act_size - kernel_size + 1
)(
    input                             clk,
    input                             reset,
    // iact write port
    input                             we_iact,
    input      [IACT_ADDR_W-1:0]     waddr_iact,
    input  signed [DATA_BITWIDTH-1:0] wdata_iact,
    // wght write port
    input                             we_wght,
    input      [WGHT_ADDR_W-1:0]     waddr_wght,
    input  signed [DATA_BITWIDTH-1:0] wdata_wght,
    // psum write port (NOUT values packed per address)
    input                             we_psum,
    input      [PSUM_ADDR_W-1:0]     waddr_psum,
    input  signed [NOUT*DATA_BITWIDTH-1:0] wdata_psum,
    // iact read port
    input                             read_req_iact,
    input      [IACT_ADDR_W-1:0]     raddr_iact,
    output signed [DATA_BITWIDTH-1:0] rdata_iact,
    // wght read port
    input                             read_req_wght,
    input      [WGHT_ADDR_W-1:0]     raddr_wght,
    output signed [DATA_BITWIDTH-1:0] rdata_wght,
    // psum read port (full NOUT-wide word)
    input                             read_req_psum,
    input      [PSUM_ADDR_W-1:0]     raddr_psum,
    output signed [NOUT*DATA_BITWIDTH-1:0] rdata_psum
);
    localparam IACT_DEPTH = 1 << IACT_ADDR_W;
    localparam WGHT_DEPTH = 1 << WGHT_ADDR_W;
    localparam PSUM_DEPTH = 1 << PSUM_ADDR_W;

    reg signed [DATA_BITWIDTH-1:0]       iact_mem [0:IACT_DEPTH-1];
    reg signed [DATA_BITWIDTH-1:0]       wght_mem [0:WGHT_DEPTH-1];
    reg signed [NOUT*DATA_BITWIDTH-1:0]  psum_mem [0:PSUM_DEPTH-1];

    reg signed [DATA_BITWIDTH-1:0]       iact_data_reg;
    reg signed [DATA_BITWIDTH-1:0]       wght_data_reg;
    reg signed [NOUT*DATA_BITWIDTH-1:0]  psum_data_reg;

    // iact synchronous read
    always @(posedge clk) begin
        if (reset)
            iact_data_reg <= {DATA_BITWIDTH{1'b0}};
        else if (read_req_iact)
            iact_data_reg <= iact_mem[raddr_iact];
    end

    // wght synchronous read
    always @(posedge clk) begin
        if (reset)
            wght_data_reg <= {DATA_BITWIDTH{1'b0}};
        else if (read_req_wght)
            wght_data_reg <= wght_mem[raddr_wght];
    end

    // psum synchronous read
    always @(posedge clk) begin
        if (reset)
            psum_data_reg <= {NOUT*DATA_BITWIDTH{1'b0}};
        else if (read_req_psum)
            psum_data_reg <= psum_mem[raddr_psum];
    end

    assign rdata_iact = iact_data_reg;
    assign rdata_wght = wght_data_reg;
    assign rdata_psum = psum_data_reg;

    // iact synchronous write
    always @(posedge clk) begin
        if (!reset && we_iact)
            iact_mem[waddr_iact] <= wdata_iact;
    end

    // wght synchronous write
    always @(posedge clk) begin
        if (!reset && we_wght)
            wght_mem[waddr_wght] <= wdata_wght;
    end

    // psum synchronous write
    always @(posedge clk) begin
        if (!reset && we_psum)
            psum_mem[waddr_psum] <= wdata_psum;
    end

endmodule
