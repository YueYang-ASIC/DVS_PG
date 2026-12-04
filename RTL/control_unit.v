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
    parameter PSUM_ADDR_W       = 6,
    parameter ROW_SEL_W         = 4,
    // Rail-settling stall in cycles (VOLT_SETTLE, TILE_ADVANCE, NEXT_COL_TILE)
    parameter VOLT_STALL        = 8,
    // Rail thresholds on nz_count (range 0..K*NOUT = 0..21)
    parameter HI_THRESH         = 10,  // nz_count > HI_THRESH  -> VDD_HI
    parameter LO_THRESH         = 5    // nz_count >= LO_THRESH -> VDD_MED, below -> VDD_LO
)(
    input  clk,
    input  rst_n,
    input  start_ext,

    // From cluster
    input                                       cluster_compute_done,
    input  signed [NOUT*DATA_BITWIDTH-1:0]      psum_out,

    // To cluster: load control
    output reg                                  load_wght,
    output reg                                  load_act,
    output wire                                 start_to_cluster,
    output reg [W_COL_BITWIDTH-1:0]             w_col_sel,
    output reg [DIAG_SEL_BITWIDTH-1:0]          a_diag_sel,
    output reg [ROW_SEL_W-1:0]                  row_select,

    // To GLB: iact/wght read control
    output reg                                  read_req_iact,
    output reg                                  read_req_wght,
    output reg [IACT_ADDR_W-1:0]               raddr_iact,
    output reg [WGHT_ADDR_W-1:0]               raddr_wght,

    // To GLB: psum write
    output reg                                  we_psum,
    output reg [PSUM_ADDR_W-1:0]               waddr_psum,
    output wire signed [NOUT*DATA_BITWIDTH-1:0] wdata_psum,

    // GLB read data, snooped for utilization tracking
    input  signed [DATA_BITWIDTH-1:0]           act_data_in,   // GLB iact rdata
    input  signed [DATA_BITWIDTH-1:0]           wght_data_in,  // GLB wght rdata

    // Top-level status
    output reg                                  read_done,

    // Per-PE rail select, bit i*7+j for PE(i,j); encoding in the header above
    output wire [48:0]                          pe_hi_en,
    output wire [48:0]                          pe_med_en,
    // Per-pass power-gate request for active-column PEs with nz_count == 0
    output wire [48:0]                          pe_pg_en
);

    // Physical array / tiling constants
    localparam PHYS_ROWS = 7;
    localparam PHYS_COLS = 7;

    localparam OFM_H     = IFM_H - kernel_size + 1;
    localparam OFM_W     = IFM_W - kernel_size + 1;
    localparam TILES_H   = (OFM_H + NOUT - 1) / NOUT;
    localparam COL_TILES = (OFM_W + NOUT - 1) / NOUT;

    // NUM_DIAGS = NOUT + kernel_size - 1 = act_size
    localparam NUM_DIAGS = NOUT + kernel_size - 1;

    // FSM states
    reg [3:0] state;

    localparam IDLE          = 4'd0;
    localparam LOAD_W        = 4'd1;
    localparam LOAD_A        = 4'd2;
    localparam COMPUTE       = 4'd3;
    localparam READOUT       = 4'd4;
    localparam FLUSH_PSUM    = 4'd5;
    localparam TILE_ADVANCE  = 4'd6;
    localparam NEXT_COL_TILE = 4'd7;
    // Rail-settling stall between LOAD_A and COMPUTE
    localparam VOLT_SETTLE   = 4'd8;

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

    // Stall counter shared by VOLT_SETTLE, NEXT_COL_TILE and TILE_ADVANCE
    reg [2:0]                            volt_stall_cnt;

    // Utilization tracker arrays
    // wgt_tap_nz[j][k]   : 1 if weight tap k of kernel row j is non-zero.
    //                      Set during LOAD_W; cleared at TILE_ADVANCE.
    reg                                  wgt_tap_nz [0:kernel_size-1][0:kernel_size-1];

    // diag_elem_nz[d][e] : 1 if activation element e of diagonal d is non-zero.
    //                      Set during LOAD_A; cleared at NEXT_COL_TILE / TILE_ADVANCE.
    reg                                  diag_elem_nz [0:NUM_DIAGS-1][0:act_size-1];

    // nz_count[i][j] : non-zero MAC count of PE(i,j), combinational, 0..21.
    reg [4:0]                            nz_count [0:PHYS_ROWS-1][0:PHYS_COLS-1];

    // Indices of the outstanding GLB read: data arrives 1 cycle after the address
    reg [W_ELEM_BITWIDTH-1:0]            w_tap_latch;   // tap index for wght_data_in
    reg [DIAG_SEL_BITWIDTH-1:0]          a_diag_latch;  // diagonal index for act_data_in
    reg [A_ELEM_BITWIDTH-1:0]            a_elem_latch;  // element index for act_data_in

    assign start_to_cluster = start_cluster && !cluster_compute_done;
    assign wdata_psum       = flush_data_reg;

    // Per-PE non-zero MAC count. Columns j >= kernel_size have no kernel row,
    // so their count is 0.
    always @(*) begin : NZ_COUNT_COMB
        integer ci, cj, co, ck;
        for (ci = 0; ci < PHYS_ROWS; ci = ci + 1) begin
            for (cj = 0; cj < PHYS_COLS; cj = cj + 1) begin
                nz_count[ci][cj] = 5'd0;
                if (cj < kernel_size) begin
                    for (co = 0; co < NOUT; co = co + 1) begin
                        for (ck = 0; ck < kernel_size; ck = ck + 1) begin
                            if (diag_elem_nz[ci+cj][co+ck] && wgt_tap_nz[cj][ck])
                                nz_count[ci][cj] = nz_count[ci][cj] + 5'd1;
                        end
                    end
                end
            end
        end
    end

    // Per-PE rail select {pe_hi_en, pe_med_en} (encoding in the file header).
    // pe_pg_en additionally gates an active-column PE with nz == 0; it is held
    // from VOLT_SETTLE until the psum rows have been flushed (gate_window).
    wire gate_window = (state == VOLT_SETTLE) || (state == COMPUTE) ||
                       (state == READOUT)     || (state == FLUSH_PSUM);
    // pe_runs[n] = 1 if PE n computes in this pass (active column, nz > 0).
    wire [48:0] pe_runs;

    genvar ig, jg;
    generate
        for (ig = 0; ig < PHYS_ROWS; ig = ig + 1) begin : ROW_VSEL
            for (jg = 0; jg < PHYS_COLS; jg = jg + 1) begin : COL_VSEL
                assign pe_hi_en[ig*PHYS_COLS+jg]  = (jg >= kernel_size) ||
                                                     (nz_count[ig][jg] > HI_THRESH);
                assign pe_med_en[ig*PHYS_COLS+jg] = (jg >= kernel_size) ||
                                                     ((nz_count[ig][jg] >= LO_THRESH) &&
                                                      (nz_count[ig][jg] <= HI_THRESH));
                // nz == 0 case of Algorithm 1: raised only inside the gating
                // window, once the count is final; during the loads the PE
                // stays powered so it can be loaded.
                assign pe_pg_en[ig*PHYS_COLS+jg]  = gate_window && (jg < kernel_size) &&
                                                     (nz_count[ig][jg] == 5'd0);
                assign pe_runs[ig*PHYS_COLS+jg]   = (jg < kernel_size) &&
                                                     (nz_count[ig][jg] != 5'd0);
            end
        end
    endgenerate

    always @(posedge clk) begin
        if (!rst_n) begin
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
            volt_stall_cnt <= 0;
            w_tap_latch    <= 0;
            a_diag_latch   <= 0;
            a_elem_latch   <= 0;
            begin : RST_WTAP integer rj, rk;
                for (rj = 0; rj < kernel_size; rj = rj + 1)
                    for (rk = 0; rk < kernel_size; rk = rk + 1)
                        wgt_tap_nz[rj][rk] <= 1'b0;
            end
            begin : RST_DIAG integer rd, re;
                for (rd = 0; rd < NUM_DIAGS; rd = rd + 1)
                    for (re = 0; re < act_size; re = re + 1)
                        diag_elem_nz[rd][re] <= 1'b0;
            end
            begin : RST_ACCUM integer ra;
                for (ra = 0; ra < NOUT; ra = ra + 1)
                    psum_accum[ra] <= 0;
            end
        end else begin
            read_req_iact <= (state == LOAD_A);
            read_req_wght <= (state == LOAD_W);

            // Non-zero flags are captured outside the case statement so that
            // data arriving one cycle after the last LOAD_W / LOAD_A request
            // (in the first cycle of LOAD_A / VOLT_SETTLE) is not missed.
            // read_req_wght / read_req_iact act as the data-valid signals: they
            // are high in the cycle the GLB read data is available.
            if (read_req_wght && (wght_data_in != 0))
                wgt_tap_nz[w_col_sel][w_tap_latch] <= 1'b1;
            if (read_req_iact && (act_data_in != 0))
                diag_elem_nz[a_diag_latch][a_elem_latch] <= 1'b1;

            case (state)

            // IDLE: wait for start; clear all utilization state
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
                volt_stall_cnt <= 0;
                w_tap_latch    <= 0;
                a_diag_latch   <= 0;
                a_elem_latch   <= 0;
                begin : IDLE_WTAP integer ij, ik;
                    for (ij = 0; ij < kernel_size; ij = ij + 1)
                        for (ik = 0; ik < kernel_size; ik = ik + 1)
                            wgt_tap_nz[ij][ik] <= 1'b0;
                end
                begin : IDLE_DIAG integer id, ie;
                    for (id = 0; id < NUM_DIAGS; id = id + 1)
                        for (ie = 0; ie < act_size; ie = ie + 1)
                            diag_elem_nz[id][ie] <= 1'b0;
                end
                if (start_ext)
                    state <= LOAD_W;
            end

            // LOAD_W: stream K weights per active PE column (j=0..K-1).
            // w_col_sel and w_tap_latch give the index for the wgt_tap_nz
            // capture above when wght_data_in is valid one cycle later.
            LOAD_W: begin
                w_col_sel   <= w_col_cnt;
                raddr_wght  <= w_col_cnt * kernel_size + w_elem_cnt;
                w_tap_latch <= w_elem_cnt;
                w_elem_cnt  <= w_elem_cnt + 1;
                load_wght   <= (w_elem_cnt != 0);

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

            // LOAD_A: stream act_size elements per diagonal (d=0..act_size-1).
            // a_diag_latch / a_elem_latch give the index for the diag_elem_nz
            // capture above when act_data_in is valid one cycle later.
            LOAD_A: begin
                load_act     <= (a_elem_cnt != 0);
                a_diag_sel   <= a_diag_cnt;
                raddr_iact   <= (tile_r * NOUT + a_diag_cnt) * IFM_W
                              + col_tile_cnt * NOUT + a_elem_cnt;
                a_diag_latch <= a_diag_cnt;
                a_elem_latch <= a_elem_cnt;
                a_elem_cnt   <= a_elem_cnt + 1;

                if (a_elem_cnt == $unsigned(NOUT + kernel_size - 2)) begin
                    a_elem_cnt <= 0;
                    a_diag_cnt <= a_diag_cnt + 1;
                    if (a_diag_cnt == $unsigned(NOUT + kernel_size - 2)) begin
                        a_diag_cnt <= 0;
                        load_act   <= 0;
                        state      <= VOLT_SETTLE;
                    end
                end
            end

            // VOLT_SETTLE: wait VOLT_STALL cycles for the per-PE rails to
            // settle at their new level, then start COMPUTE. nz_count is final
            // after the first VOLT_SETTLE cycle (last activation captured).
            VOLT_SETTLE: begin
                if (volt_stall_cnt < $unsigned(VOLT_STALL - 1)) begin
                    volt_stall_cnt <= volt_stall_cnt + 1;
                end else begin
                    volt_stall_cnt <= 0;
                    state          <= COMPUTE;
                end
            end

            // COMPUTE: assert start_cluster, wait for cluster_compute_done
            COMPUTE: begin
                start_cluster <= 1;
                // If every active-column PE is power-gated (all nz == 0), no PE
                // runs and none reports done: the pass output is all zero.
                if (cluster_compute_done || (pe_runs == 49'd0)) begin
                    start_cluster <= 0;
                    row_select    <= 0;
                    state         <= READOUT;
                end
            end

            // READOUT: capture cluster output rows into psum_accum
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

            // FLUSH_PSUM: write psum_accum rows to GLB psum_mem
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

            // NEXT_COL_TILE: stall, clear diag_elem_nz, advance col_tile_cnt,
            // then LOAD_A. wgt_tap_nz is kept: the weights are the same for all
            // column tiles of a row tile.
            NEXT_COL_TILE: begin
                if (volt_stall_cnt < $unsigned(VOLT_STALL - 1)) begin
                    volt_stall_cnt <= volt_stall_cnt + 1;
                end else begin
                    volt_stall_cnt <= 0;
                    begin : NCT_DIAG integer nd, ne;
                        for (nd = 0; nd < NUM_DIAGS; nd = nd + 1)
                            for (ne = 0; ne < act_size; ne = ne + 1)
                                diag_elem_nz[nd][ne] <= 1'b0;
                    end
                    col_tile_cnt <= col_tile_cnt + 1;
                    a_diag_cnt   <= 0;
                    a_elem_cnt   <= 0;
                    row_select   <= 0;
                    state        <= LOAD_A;
                end
            end

            // TILE_ADVANCE: stall, clear both tracker arrays, then LOAD_W (or IDLE when done)
            TILE_ADVANCE: begin
                we_psum <= 0;
                if (volt_stall_cnt < $unsigned(VOLT_STALL - 1)) begin
                    volt_stall_cnt <= volt_stall_cnt + 1;
                end else begin
                    volt_stall_cnt <= 0;
                    begin : TA_WTAP integer tj, tk;
                        for (tj = 0; tj < kernel_size; tj = tj + 1)
                            for (tk = 0; tk < kernel_size; tk = tk + 1)
                                wgt_tap_nz[tj][tk] <= 1'b0;
                    end
                    begin : TA_DIAG integer td, te;
                        for (td = 0; td < NUM_DIAGS; td = td + 1)
                            for (te = 0; te < act_size; te = te + 1)
                                diag_elem_nz[td][te] <= 1'b0;
                    end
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
            end

            default: state <= IDLE;

            endcase
        end
    end

endmodule
