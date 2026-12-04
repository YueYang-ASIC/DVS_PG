`timescale 1ns / 1ps
 
module pe_ctrl #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 4,
    parameter kernel_size   = 3,
    parameter act_size      = 5,
    parameter NOUT          = act_size - kernel_size + 1,
    parameter W_READ_ADDR   = 0,
    parameter A_READ_ADDR   = kernel_size,
    parameter PSUM_ADDR     = kernel_size + act_size
)(
    input  clk,
    input  rst_n,

    // From cluster controller
    input  signed [DATA_BITWIDTH-1:0]          act_in,
    input  signed [DATA_BITWIDTH-1:0]          filt_in,
    input                                      load_en_wght,
    input                                      load_en_act,
    input                                      start,

    // Feedback from SPad (1-cycle read latency)
    input  signed [DATA_BITWIDTH-1:0]          r_data,

    // Feedback from MAC accumulator
    input  signed [DATA_BITWIDTH-1:0]          psum_reg,

    // To SPad
    output reg                                 read_en,
    output reg                                 write_en,
    output reg [ADDR_BITWIDTH-1:0]             r_addr,
    output reg [ADDR_BITWIDTH-1:0]             w_addr,
    output reg signed [DATA_BITWIDTH-1:0]      w_data,

    // To MAC
    output reg                                 mac_en,
    output reg signed [DATA_BITWIDTH-1:0]      X,
    output reg signed [DATA_BITWIDTH-1:0]      W,
    output reg                                 sum_in_zero,

    // To PE_RS ports. pe_out is packed from psum_buf[] with fixed-index
    // assigns, avoiding a variable part-select on the left of an NBA.
    output wire signed [NOUT*DATA_BITWIDTH-1:0] pe_out,
    output reg                                  compute_done,
    output reg                                  load_done
);

    // One register per output element.
    reg signed [DATA_BITWIDTH-1:0] psum_buf [0:NOUT-1];

    genvar pb;
    generate
        for (pb = 0; pb < NOUT; pb = pb + 1) begin : PACK_OUT
            assign pe_out[pb*DATA_BITWIDTH +: DATA_BITWIDTH] = psum_buf[pb];
        end
    endgenerate

    reg [2:0] state;
    localparam IDLE       = 3'd0;
    localparam LOAD_W     = 3'd1;
    localparam LOAD_A     = 3'd2;
    localparam READ_W     = 3'd3;
    localparam READ_A     = 3'd4;
    localparam COMPUTE    = 3'd5;
    localparam WRITE_PSUM = 3'd6;

    reg [7:0] cnt;      // loader counter
    reg [7:0] out_idx;  // 0..NOUT-1
    reg [7:0] k_idx;    // 0..kernel_size

    // SPad read addresses for tap k_idx of output out_idx
    wire [ADDR_BITWIDTH-1:0] a_off     = out_idx + k_idx;
    wire [ADDR_BITWIDTH-1:0] w_addr_k  = W_READ_ADDR + k_idx;
    wire [ADDR_BITWIDTH-1:0] a_addr_ik = A_READ_ADDR + a_off;

    always @(posedge clk) begin
        if (!rst_n) begin
            state        <= IDLE;
            read_en      <= 1'b0;
            write_en     <= 1'b0;
            r_addr       <= {ADDR_BITWIDTH{1'b0}};
            w_addr       <= {ADDR_BITWIDTH{1'b0}};
            w_data       <= {DATA_BITWIDTH{1'b0}};
            X            <= {DATA_BITWIDTH{1'bX}};
            W            <= {DATA_BITWIDTH{1'bX}};
            mac_en       <= 1'b0;
            sum_in_zero  <= 1'b1;
            cnt          <= 8'd0;
            out_idx      <= 8'd0;
            k_idx        <= 8'd0;
            compute_done <= 1'b0;
            load_done    <= 1'b0;
            begin : RST_BUF integer rb;
                for (rb = 0; rb < NOUT; rb = rb + 1)
                    psum_buf[rb] <= {DATA_BITWIDTH{1'b0}};
            end
        end else begin
            // Defaults each cycle
            read_en      <= 1'b0;
            write_en     <= 1'b0;
            mac_en       <= 1'b0;
            compute_done <= 1'b0;
            load_done    <= 1'b0;
            sum_in_zero  <= 1'b1;

            case (state)

                IDLE: begin
                    if (load_en_wght) begin
                        cnt      <= 8'd0;
                        w_addr   <= W_READ_ADDR;
                        w_data   <= filt_in;
                        write_en <= 1'b1;
                        state    <= LOAD_W;
                    end else if (load_en_act) begin
                        cnt      <= 8'd0;
                        w_addr   <= A_READ_ADDR;
                        w_data   <= act_in;
                        write_en <= 1'b1;
                        state    <= LOAD_A;
                    end else if (start) begin
                        out_idx  <= 8'd0;
                        k_idx    <= 8'd0;
                        r_addr   <= a_addr_ik;
                        read_en  <= 1'b1;
                        state    <= READ_W;
                    end
                end

                // LOAD_W: write kernel_size weights into the SPad
                LOAD_W: begin
                    write_en <= 1'b1;
                    w_data   <= filt_in;
                    if (cnt == (kernel_size - 1)) begin
                        load_done <= 1'b1;
                        write_en  <= 1'b0;
                        cnt       <= 8'd0;
                        state     <= IDLE;
                    end else begin
                        cnt    <= cnt + 1'b1;
                        w_addr <= w_addr + 1'b1;
                        state  <= LOAD_W;
                    end
                end

                // LOAD_A: write act_size activations into the SPad
                LOAD_A: begin
                    write_en <= 1'b1;
                    w_data   <= act_in;
                    if (cnt == (act_size - 1)) begin
                        load_done <= 1'b1;
                        r_addr    <= W_READ_ADDR;
                        read_en   <= 1'b1;
                        write_en  <= 1'b0;
                        cnt       <= 8'd0;
                        state     <= IDLE;
                    end else begin
                        cnt    <= cnt + 1'b1;
                        w_addr <= w_addr + 1'b1;
                        state  <= LOAD_A;
                    end
                end

                // READ_W: capture W from r_data, request activation read
                READ_W: begin
                    W       <= r_data;
                    k_idx   <= k_idx + 1'b1;
                    read_en <= 1'b1;
                    state   <= READ_A;
                end

                // READ_A: capture activation and fire the MAC. k_idx was
                // already incremented in READ_W, so k_idx == 1 is the first tap.
                READ_A: begin
                    X           <= r_data;
                    read_en     <= 1'b1;
                    r_addr      <= w_addr_k;
                    mac_en      <= 1'b1;
                    sum_in_zero <= (k_idx == 8'd1);
                    state       <= COMPUTE;
                end

                // COMPUTE: continue taps or move to WRITE_PSUM
                COMPUTE: begin
                    if (k_idx == kernel_size) begin
                        r_addr  <= W_READ_ADDR;
                        read_en <= 1'b1;
                        state   <= WRITE_PSUM;
                    end else begin
                        r_addr  <= a_addr_ik;
                        read_en <= 1'b1;
                        state   <= READ_W;
                    end
                end

                // WRITE_PSUM: store result, advance output element
                WRITE_PSUM: begin
                    // The result goes to the output register only, not to the
                    // SPad, which holds just the kernel row and the activation
                    // row (kernel_size + act_size entries).
                    psum_buf[out_idx] <= psum_reg;
                    k_idx    <= 8'd0;
                    if (out_idx == (NOUT - 1)) begin
                        compute_done <= 1'b1;
                        out_idx      <= 8'd0;
                        state        <= IDLE;
                    end else begin
                        r_addr  <= a_addr_ik - 2;
                        read_en <= 1'b1;
                        out_idx <= out_idx + 1'b1;
                        state   <= READ_W;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
