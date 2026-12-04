`timescale 1ns / 1ps
 
module control_unit #(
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
    parameter PSUM_ADDR_W       = 6,  // passed from top; default safe value
    parameter ROW_SEL_W         = 4   // fixed 4-bit row selector (addresses up to PHYS_ROWS=7)
)(
    input  clk,
    input  reset,
    input  start_ext,

    // From cluster
    input                                       cluster_compute_done,
    input  signed [NOUT*DATA_BITWIDTH-1:0]      psum_out,

    // To cluster - load control
    output reg                                  load_wght,
    output reg                                  load_act,
    output wire                                 start_to_cluster,  // combinatorial deassert
    output reg [W_COL_BITWIDTH-1:0]             w_col_sel,
    output reg [DIAG_SEL_BITWIDTH-1:0]          a_diag_sel,
    output reg [ROW_SEL_W-1:0]                  row_select,

    // To GLB - iact/wght read control
    output reg                                  read_req_iact,
    output reg                                  read_req_wght,
    output reg [IACT_ADDR_W-1:0]               raddr_iact,
    output reg [WGHT_ADDR_W-1:0]               raddr_wght,

    // To GLB - psum write
    output reg                                  we_psum,
    output reg [PSUM_ADDR_W-1:0]               waddr_psum,
    output wire signed [NOUT*DATA_BITWIDTH-1:0] wdata_psum,  // = flush_data_reg

    // Top-level status
    output reg                                  read_done
);

    // Physical array constants - must match cluster
    localparam PHYS_ROWS = 7;
    localparam PHYS_COLS = 7;

    // Tiling geometry
    localparam OFM_H     = IFM_H - kernel_size + 1;
    localparam OFM_W     = IFM_W - kernel_size + 1;
    localparam TILES_H   = (OFM_H + NOUT - 1) / NOUT;
    localparam COL_TILES = (OFM_W + PHYS_COLS - 1) / PHYS_COLS;

    // FSM states
    reg [2:0] state;

    localparam IDLE          = 3'd0;
    localparam LOAD_W        = 3'd1;
    localparam LOAD_A        = 3'd2;
    localparam COMPUTE       = 3'd3;
    localparam READOUT       = 3'd4;
    localparam FLUSH_PSUM    = 3'd5;
    localparam TILE_ADVANCE  = 3'd6;
    localparam NEXT_COL_TILE = 3'd7;

    // Internal registers
    reg                                  start_cluster;
    reg [W_COL_BITWIDTH-1:0]             w_col_cnt;
    reg [W_ELEM_BITWIDTH-1:0]            w_elem_cnt;
    reg [DIAG_SEL_BITWIDTH-1:0]          a_diag_cnt;
    reg [A_ELEM_BITWIDTH-1:0]            a_elem_cnt;
    reg [$clog2(TILES_H+1)-1:0]          tile_r;
    reg [$clog2(COL_TILES+1)-1:0]        col_tile_cnt;
    reg signed [NOUT*DATA_BITWIDTH-1:0]  psum_accum [0:NOUT-1];
    reg signed [NOUT*DATA_BITWIDTH-1:0]  flush_data_reg;
    reg [ROW_SEL_W-1:0]                  flush_row;

    // Combinatorial outputs
    // start_to_cluster: immediately deasserts when compute_done fires,
    // so PE[0][0] sees start=0 on the same posedge it first enters IDLE.
    assign start_to_cluster = start_cluster && !cluster_compute_done;

    // wdata_psum is the registered flush buffer - no extra latency added.
    assign wdata_psum = flush_data_reg;

    // Main FSM
    always @(posedge clk) begin
        if (reset) begin
            state          <= IDLE;
            load_wght      <= 0;
            load_act       <= 0;
            start_cluster  <= 0;
            w_col_sel      <= 0;
            w_col_cnt      <= 0;
            w_elem_cnt     <= 0;
            a_diag_sel     <= 0;
            a_diag_cnt     <= 0;
            a_elem_cnt     <= 0;
            row_select     <= 0;
            raddr_iact     <= 0;
            raddr_wght     <= 0;
            read_req_iact  <= 0;
            read_req_wght  <= 0;
            read_done      <= 0;
            we_psum        <= 0;
            waddr_psum     <= 0;
            flush_data_reg <= 0;
            tile_r         <= 0;
            flush_row      <= 0;
            col_tile_cnt   <= 0;
            begin : RST_ACCUM integer ra;
                for (ra = 0; ra < NOUT; ra = ra + 1)
                    psum_accum[ra] <= 0;
            end
        end else begin
            read_req_iact <= (state == LOAD_A);
            read_req_wght <= (state == LOAD_W);

            case (state)

            // IDLE: wait for start
            IDLE: begin
                load_wght      <= 0;
                load_act       <= 0;
                start_cluster  <= 0;
                w_col_sel      <= 0;
                w_col_cnt      <= 0;
                w_elem_cnt     <= 0;
                a_diag_sel     <= 0;
                a_diag_cnt     <= 0;
                a_elem_cnt     <= 0;
                row_select     <= 0;
                raddr_iact     <= 0;
                raddr_wght     <= 0;
                read_req_iact  <= 0;
                read_req_wght  <= 0;
                read_done      <= 0;
                we_psum        <= 0;
                waddr_psum     <= 0;
                flush_data_reg <= 0;
                tile_r         <= 0;
                flush_row      <= 0;
                col_tile_cnt   <= 0;
                if (start_ext)
                    state <= LOAD_W;
            end

            // LOAD_W: stream kernel_size weights per active PE column.
            LOAD_W: begin
                w_col_sel  <= w_col_cnt;
                raddr_wght <= w_col_cnt * kernel_size + w_elem_cnt;
                w_elem_cnt <= w_elem_cnt + 1;
                load_wght  <= (w_elem_cnt != 0);

                if (w_elem_cnt == $unsigned(kernel_size - 1)) begin
                    w_elem_cnt <= 0;
                    w_col_cnt  <= w_col_cnt + 1;
                    if (w_col_cnt == kernel_size - 1) begin
                        w_col_cnt <= 0;
                        load_wght <= 0;
                        state     <= LOAD_A;
                    end
                end
            end

            // LOAD_A: stream activations along each diagonal.
            LOAD_A: begin
                load_act   <= (a_elem_cnt != 0);
                a_diag_sel <= a_diag_cnt;
                raddr_iact <= (tile_r * NOUT  + a_diag_cnt) * IFM_W
                            + col_tile_cnt * PHYS_COLS + a_elem_cnt;
                a_elem_cnt <= a_elem_cnt + 1;

                if (a_elem_cnt == $unsigned(NOUT + kernel_size - 2)) begin
                    a_elem_cnt <= 0;
                    a_diag_cnt <= a_diag_cnt + 1;
                    if (a_diag_cnt == $unsigned(NOUT + kernel_size - 2)) begin
                        a_diag_cnt <= 0;
                        load_act   <= 0;
                        state      <= COMPUTE;
                    end
                end
            end

            // COMPUTE: assert start_cluster, wait for cluster_compute_done
            COMPUTE: begin
                start_cluster <= 1;
                if (cluster_compute_done) begin
                    start_cluster <= 0;
                    row_select    <= 0;
                    state         <= READOUT;
                end
            end

            // READOUT: capture cluster output rows into psum_accum.
            READOUT: begin
                start_cluster          <= 0;
                psum_accum[row_select] <= psum_out;
                row_select             <= row_select + 1;

                if (row_select == $unsigned(NOUT - 1)) begin
                    row_select <= 0;
                    flush_row  <= 0;
                    state      <= FLUSH_PSUM;
                end
            end

            // NEXT_COL_TILE: advance col_tile_cnt, go to LOAD_A.
            NEXT_COL_TILE: begin
                col_tile_cnt <= col_tile_cnt + 1;
                a_diag_cnt   <= 0;
                a_elem_cnt   <= 0;
                row_select   <= 0;
                state        <= LOAD_A;
            end

            // FLUSH_PSUM: write psum_accum rows to GLB psum_mem.
            FLUSH_PSUM: begin
                if (flush_row < NOUT)
                    flush_data_reg <= psum_accum[flush_row];
                we_psum    <= 1;
                waddr_psum <= (tile_r * NOUT + flush_row) * COL_TILES + col_tile_cnt;
                flush_row  <= flush_row + 1;

                if (flush_row == NOUT) begin
                    we_psum   <= 0;
                    flush_row <= 0;
                    if (col_tile_cnt < $unsigned(COL_TILES - 1))
                        state <= NEXT_COL_TILE;
                    else
                        state <= TILE_ADVANCE;
                end
            end

            // TILE_ADVANCE: increment tile_r; reload weights for next row tile.
            TILE_ADVANCE: begin
                we_psum      <= 0;
                w_col_cnt    <= 0;
                w_elem_cnt   <= 0;
                a_diag_cnt   <= 0;
                a_elem_cnt   <= 0;
                col_tile_cnt <= 0;

                if (tile_r < $unsigned(TILES_H - 1)) begin
                    tile_r <= tile_r + 1;
                    state  <= LOAD_W;
                end else begin
                    tile_r    <= 0;
                    read_done <= 1;
                    state     <= IDLE;
                end
            end

            default: state <= IDLE;

            endcase
        end
    end

endmodule
