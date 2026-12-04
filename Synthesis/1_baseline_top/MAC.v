`timescale 1ns / 1ps

module MAC #(
    parameter IN_BITWIDTH  = 16,
    parameter OUT_BITWIDTH = 16
)(
    input                         clk,
    input                         reset,     // synchronous active-high reset
    input                         en,
    input   [IN_BITWIDTH-1:0]     a_in,
    input   [IN_BITWIDTH-1:0]     w_in,
    input   [OUT_BITWIDTH-1:0]    sum_in,
    output reg  [OUT_BITWIDTH-1:0]    out
);

    always @(posedge clk) begin
        if (reset) begin 
            out      <= {OUT_BITWIDTH{1'b0}};
        end 
        else if (en) begin 
            out      <= a_in * w_in  + sum_in;    // mac
        end
    end

endmodule
