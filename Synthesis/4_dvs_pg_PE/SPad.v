`timescale 1ns / 1ps


module SPad #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 9
)(
    input                         clk,
    input                         rst_n,      // active-low synchronous reset
    input                         read_req,   // read enable
    input                         write_en,   // write enable
    input  [ADDR_BITWIDTH-1:0]    r_addr,     // read address
    input  [ADDR_BITWIDTH-1:0]    w_addr,     // write address
    input  [DATA_BITWIDTH-1:0]    w_data,     // write data
    output [DATA_BITWIDTH-1:0]    r_data      // registered read data (1-cycle latency)
);

    reg [DATA_BITWIDTH-1:0] mem  [0:(1 << ADDR_BITWIDTH) - 1];
    reg [DATA_BITWIDTH-1:0] data;

    always @(posedge clk) begin
        if (!rst_n)
            data <= {DATA_BITWIDTH{1'b0}};
        else if (read_req)
            data <= mem[r_addr];
    end

    assign r_data = data;

    // Writes are blocked while in reset.
    always @(posedge clk) begin
        if (rst_n && write_en)
            mem[w_addr] <= w_data;
    end

endmodule
