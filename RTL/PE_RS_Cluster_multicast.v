
`timescale 1ns / 1ps
 
module PE_RS_Cluster_multicast #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 4,
    parameter kernel_size   = 3,
    parameter act_size      = 9,
    parameter NOUT          = act_size - kernel_size + 1,
    parameter I_W           = 4,
    parameter J_W           = 4
)(
    input  clk,
    input  rst_n,
    input  start,

    // Data Loading Interface
    input  signed [DATA_BITWIDTH-1:0]  act_in,
    input  signed [DATA_BITWIDTH-1:0]  wght_in,
    input                              load_act,
    input                              load_wght,
    input  [J_W-1:0]                   w_col_sel,   // which column receives this weight beat
    input  [J_W+I_W:0]                 a_diag_sel,  // selects diagonal by (i+j)

    // Output row select (4 bits, rows 0..6)
    input  [3:0]                        row_select,

    // NOUT outputs of the selected row, packed as in PE_RS
    output reg signed [NOUT*DATA_BITWIDTH-1:0] psum_out,
    output                                     cluster_compute_done,

    // Rail select, bit i*7+j drives PE[i][j]
    input [48:0]                            pe_hi_en,
    input [48:0]                            pe_med_en,
    // Per-pass power-gate request (active-column PE with no non-zero MAC).
    input [48:0]                            pe_pg_en,

    // Header SLEEP and isolation controls decoded inside each PE_RS, bit
    // i*7+j. Exported so they stay observable and synthesis keeps all 49 PEs.
    output [48:0]                           sleep_hi_bus,
    output [48:0]                           sleep_med_bus,
    output [48:0]                           sleep_lo_bus,
    output [48:0]                           iso_en_bus
);

    localparam PHYS_ROWS = 7;
    localparam PHYS_COLS = 7;
    localparam D_W       = J_W + I_W;

    wire signed [NOUT*DATA_BITWIDTH-1:0] pe_outputs [0:PHYS_ROWS-1][0:PHYS_COLS-1];
    wire                                 pe_done    [0:PHYS_ROWS-1][0:PHYS_COLS-1];

    wire load_act_dist  [0:PHYS_ROWS-1][0:PHYS_COLS-1];
    wire load_wght_dist [0:PHYS_COLS-1];

    genvar i, j;

    // Weight multicast to column w_col_sel. Row 0's select bits stand for the
    // column: OFF {11} marks a structurally idle column (j >= kernel_size).
    generate
        for (j = 0; j < PHYS_COLS; j = j + 1) begin : COL_DIST
            assign load_wght_dist[j] = load_wght
                                       && (j[J_W-1:0] == w_col_sel)
                                       && ~(pe_hi_en[j] & pe_med_en[j]);
        end
    endgenerate

    generate
        for (i = 0; i < PHYS_ROWS; i = i + 1) begin : ROW_GEN
            for (j = 0; j < PHYS_COLS; j = j + 1) begin : COL_GEN

                // Activation multicast to diagonal i+j == a_diag_sel; OFF PEs skipped
                assign load_act_dist[i][j] = load_act
                                             && ((i + j) == a_diag_sel)
                                             && ~(pe_hi_en[i*PHYS_COLS+j] & pe_med_en[i*PHYS_COLS+j]);

                PE_RS #(
                    .DATA_BITWIDTH(DATA_BITWIDTH),
                    .ADDR_BITWIDTH(ADDR_BITWIDTH),
                    .kernel_size  (kernel_size),
                    .act_size     (act_size),
                    .NOUT         (NOUT),
                    .I_W          (I_W),
                    .J_W          (J_W),
                    .ARRAY_COLS   (PHYS_COLS)
                ) pe_inst (
                    .clk          (clk),
                    .rst_n        (rst_n),
                    .pe_i         (i[I_W-1:0]),
                    .pe_j         (j[J_W-1:0]),
                    .act_in       (act_in),
                    .filt_in      (wght_in),
                    .load_en_wght (load_wght_dist[j]),
                    .load_en_act  (load_act_dist[i][j]),
                    // OFF and pass-gated PEs do not start
                    .start        (start && ~(pe_hi_en[i*PHYS_COLS+j] & pe_med_en[i*PHYS_COLS+j])
                                         && ~pe_pg_en[i*PHYS_COLS+j]),
                    .pe_out       (pe_outputs[i][j]),
                    .compute_done (pe_done[i][j]),
                    .load_done    (),
                    // Power pins: connected through the UPF
                    .VDD_INT      (),
                    .VDD_HI       (),
                    .VDD_MED      (),
                    .VDD_LO       (),
                    .VSS          (),
                    // A pass-gated PE is driven to {11} = OFF
                    .pe_hi_en     (pe_hi_en [i*PHYS_COLS+j] | pe_pg_en[i*PHYS_COLS+j]),
                    .pe_med_en    (pe_med_en[i*PHYS_COLS+j] | pe_pg_en[i*PHYS_COLS+j]),
                    .sleep_hi     (sleep_hi_bus [i*PHYS_COLS+j]),
                    .sleep_med    (sleep_med_bus[i*PHYS_COLS+j]),
                    .sleep_lo     (sleep_lo_bus [i*PHYS_COLS+j]),
                    .iso_en       (iso_en_bus   [i*PHYS_COLS+j])
                );
            end
        end
    endgenerate

    // Row accumulation: col_prefix[r][o][c] = sum of pe_outputs[r][0..c-1]
    // for output element o. OFF and pass-gated PEs add nothing.
    wire signed [DATA_BITWIDTH-1:0]      col_prefix    [0:PHYS_ROWS-1][0:NOUT-1][0:PHYS_COLS];
    wire signed [NOUT*DATA_BITWIDTH-1:0] row_accumulated[0:PHYS_ROWS-1];
    wire signed [NOUT*DATA_BITWIDTH-1:0] relu_out       [0:PHYS_ROWS-1];

    genvar r, o, c_p;
    generate
        for (r = 0; r < PHYS_ROWS; r = r + 1) begin : ROW_SUM
            for (o = 0; o < NOUT; o = o + 1) begin : OUT_SUM
                localparam UP = (o+1)*DATA_BITWIDTH - 1;
                localparam DN = o*DATA_BITWIDTH;

                assign col_prefix[r][o][0] = {DATA_BITWIDTH{1'b0}};

                for (c_p = 0; c_p < PHYS_COLS; c_p = c_p + 1) begin : COL_ACC
                    assign col_prefix[r][o][c_p+1] =
                        (~(pe_hi_en[r*PHYS_COLS+c_p] & pe_med_en[r*PHYS_COLS+c_p])
                         && ~pe_pg_en[r*PHYS_COLS+c_p])
                        ? col_prefix[r][o][c_p] + pe_outputs[r][c_p][UP:DN]
                        : col_prefix[r][o][c_p];
                end

                assign row_accumulated[r][UP:DN] = col_prefix[r][o][PHYS_COLS];

                // ReLU; a row whose column-0 PE is OFF outputs 0
                assign relu_out[r][UP:DN] =
                    (pe_hi_en[r*PHYS_COLS] & pe_med_en[r*PHYS_COLS])
                        ? {DATA_BITWIDTH{1'b0}}
                        : (row_accumulated[r][UP])
                            ? {DATA_BITWIDTH{1'b0}}
                            : row_accumulated[r][UP:DN];


            end
        end
    endgenerate

    // Done when any PE that ran in this pass reports done (all running PEs take
    // the same number of cycles). A structurally idle or pass-gated PE is masked,
    // since its outputs are isolated.
    wire [PHYS_ROWS*PHYS_COLS-1:0] pe_done_run;
    genvar di, dj;
    generate
        for (di = 0; di < PHYS_ROWS; di = di + 1) begin : DONE_ROW
            for (dj = 0; dj < PHYS_COLS; dj = dj + 1) begin : DONE_COL
                assign pe_done_run[di*PHYS_COLS+dj] = pe_done[di][dj]
                    && ~(pe_hi_en[di*PHYS_COLS+dj] & pe_med_en[di*PHYS_COLS+dj])
                    && ~pe_pg_en[di*PHYS_COLS+dj];
            end
        end
    endgenerate
    assign cluster_compute_done = |pe_done_run;

    wire signed [PHYS_ROWS*NOUT*DATA_BITWIDTH-1:0] relu_out_flat;
    genvar rf;
    generate
        for (rf = 0; rf < PHYS_ROWS; rf = rf + 1) begin : FLAT_PACK
            assign relu_out_flat[rf*NOUT*DATA_BITWIDTH +: NOUT*DATA_BITWIDTH] = relu_out[rf];
        end
    endgenerate

    // row_select picks one row's NOUT outputs
    always @(*) begin
        psum_out = relu_out_flat[row_select * (NOUT*DATA_BITWIDTH) +: (NOUT*DATA_BITWIDTH)];
    end

endmodule
