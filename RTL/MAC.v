`timescale 1ns / 1ps

 module MAC #(
    parameter IN_BITWIDTH  = 16,
    parameter OUT_BITWIDTH = 16
)(
    input                         clk,
    input                         rst_n,     // active-low synchronous reset
    input                         en,        // register enable
    input   [IN_BITWIDTH-1:0]     a_in,      // activation operand
    input   [IN_BITWIDTH-1:0]     w_in,      // weight operand
    input   [OUT_BITWIDTH-1:0]    sum_in,    // partial sum input (0 = fresh accumulation)
    output reg  [OUT_BITWIDTH-1:0]    out    // accumulated output
);

    always @(posedge clk) begin
        if (!rst_n)
            out <= {OUT_BITWIDTH{1'b0}};
        else if (en)
            out <= a_in * w_in + sum_in;
    end

endmodule
