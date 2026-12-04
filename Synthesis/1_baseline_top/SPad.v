`timescale 1ns / 1ps

module SPad #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 9
)(
    input clk,
    input reset,
    input read_req,
    input write_en,
    input [ADDR_BITWIDTH-1:0] r_addr,
    input [ADDR_BITWIDTH-1:0] w_addr,
    input [DATA_BITWIDTH-1:0] w_data,
    output [DATA_BITWIDTH-1:0] r_data
);

    // Size: 2^ADDR_BITWIDTH words of DATA_BITWIDTH bits
    reg [DATA_BITWIDTH-1:0] mem [0:(1 << ADDR_BITWIDTH) - 1];
    reg [DATA_BITWIDTH-1:0] data;

    // READ Process 
    always @(posedge clk) begin
        if (reset) begin
            data <= 0;
        end 
	else if (read_req) begin
            data <= mem[r_addr];
        end 
	else begin
            data <= data;   
        end
    end

    assign r_data = data;

    // WRITE Process
    always @(posedge clk) begin
        if (!reset && write_en) begin
            mem[w_addr] <= w_data;
        end
    end

endmodule
