
`timescale 1ns / 1ps
 
module PE_RS_Cluster_multicast #(
    parameter DATA_BITWIDTH = 16,
    parameter ADDR_BITWIDTH = 4,
    parameter kernel_size   = 3,
    parameter act_size      = 5,
    parameter NOUT          = act_size - kernel_size + 1,
    parameter I_W           = 4,
    parameter J_W           = 4
)(
    input  clk,
    input  reset,
    input  start,

    // Data Loading Interface
    input  signed [DATA_BITWIDTH-1:0]  act_in,
    input  signed [DATA_BITWIDTH-1:0]  wght_in,
    input                              load_act,
    input                              load_wght,
    input  [J_W-1:0]                   w_col_sel,   // which column receives this weight beat
    input  [J_W+I_W:0]                 a_diag_sel,  // selects diagonal by (i+j)

    // Per-PE enable: bit [i*PHYS_COLS+j] enables PE[i][j].
    input  [48:0]                       pe_en,

    // Output Control - fixed 4-bit width to address up to 7 rows
    input  [3:0]                        row_select,

    // Output width matches PE_RS output width (packed vector)
    output reg signed [NOUT*DATA_BITWIDTH-1:0] psum_out,
    output                                     cluster_compute_done
);

    // Physical array constants - always 7x7
    localparam PHYS_ROWS = 7;
    localparam PHYS_COLS = 7;
    localparam D_W       = J_W + I_W;

    // Wires for PE Interconnect - sized to physical array
    wire signed [NOUT*DATA_BITWIDTH-1:0] pe_outputs [0:PHYS_ROWS-1][0:PHYS_COLS-1];
    wire                                 pe_done    [0:PHYS_ROWS-1][0:PHYS_COLS-1];

    // Load Enable distribution
    wire load_act_dist  [0:PHYS_ROWS-1][0:PHYS_COLS-1];
    wire load_wght_dist [0:PHYS_COLS-1];

    // 1. Instantiate the 7x7 PE Array
    genvar i, j;

    // Column-level weight distribution - gated by pe_en (use row 0 as proxy)
    generate
        for (j = 0; j < PHYS_COLS; j = j + 1) begin : COL_DIST
            assign load_wght_dist[j] = load_wght
                                       && (j[J_W-1:0] == w_col_sel)
                                       && pe_en[j];   // pe_en[0*PHYS_COLS+j]
        end
    endgenerate

    generate
        for (i = 0; i < PHYS_ROWS; i = i + 1) begin : ROW_GEN
            for (j = 0; j < PHYS_COLS; j = j + 1) begin : COL_GEN

                // Activation diagonal distribution - gated by pe_en
                assign load_act_dist[i][j] = load_act
                                             && ((i + j) == a_diag_sel)
                                             && pe_en[i*PHYS_COLS+j];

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
                    .reset        (reset),
                    .pe_i         (i[I_W-1:0]),
                    .pe_j         (j[J_W-1:0]),
                    .act_in       (act_in),
                    .filt_in      (wght_in),
                    .load_en_wght (load_wght_dist[j]),
                    .load_en_act  (load_act_dist[i][j]),
                    // Start gated: inactive PEs do not enter compute FSM
                    .start        (start && pe_en[i*PHYS_COLS+j]),
                    .pe_out       (pe_outputs[i][j]),
                    .compute_done (pe_done[i][j]),
                    .load_done    ()
                );
            end
        end
    endgenerate

    // 2. Horizontal Accumulation - prefix-sum across PHYS_COLS columns
    //    col_prefix[r][o][c] = sum of pe_outputs[r][0..c-1] for output element o
    //    Disabled PEs (pe_en = 0) contribute 0.
    //    Disabled rows produce 0 after the ReLU gate.
    wire signed [DATA_BITWIDTH-1:0]      col_prefix    [0:PHYS_ROWS-1][0:NOUT-1][0:PHYS_COLS];
    wire signed [NOUT*DATA_BITWIDTH-1:0] row_accumulated[0:PHYS_ROWS-1];
    wire signed [NOUT*DATA_BITWIDTH-1:0] relu_out       [0:PHYS_ROWS-1];

    genvar r, o, c_p;
    generate
        for (r = 0; r < PHYS_ROWS; r = r + 1) begin : ROW_SUM
            for (o = 0; o < NOUT; o = o + 1) begin : OUT_SUM
                localparam UP = (o+1)*DATA_BITWIDTH - 1;
                localparam DN = o*DATA_BITWIDTH;

                // Seed: column 0 prefix is zero
                assign col_prefix[r][o][0] = {DATA_BITWIDTH{1'b0}};

                // Prefix accumulation - disabled columns pass through without adding
                for (c_p = 0; c_p < PHYS_COLS; c_p = c_p + 1) begin : COL_ACC
                    assign col_prefix[r][o][c_p+1] =
                        pe_en[r*PHYS_COLS+c_p]
                        ? col_prefix[r][o][c_p] + pe_outputs[r][c_p][UP:DN]
                        : col_prefix[r][o][c_p];
                end

                assign row_accumulated[r][UP:DN] = col_prefix[r][o][PHYS_COLS];

                // ReLU: disabled rows -> 0; active rows -> clip negatives to 0
                assign relu_out[r][UP:DN] =
                    (!pe_en[r*PHYS_COLS])          // col-0 as row-active proxy
                        ? {DATA_BITWIDTH{1'b0}}
                        : (row_accumulated[r][UP])
                            ? {DATA_BITWIDTH{1'b0}}
                            : row_accumulated[r][UP:DN];

            end
        end
    endgenerate

    // 3. Output Logic

    // PE[0][0] is always in the active rectangle (kernel_size >= 1, NOUT >= 1)
    assign cluster_compute_done = pe_done[0][0];

    // Pack all PHYS_ROWS (7) relu_out rows into a flat vector for variable part-select
    wire signed [PHYS_ROWS*NOUT*DATA_BITWIDTH-1:0] relu_out_flat;
    genvar rf;
    generate
        for (rf = 0; rf < PHYS_ROWS; rf = rf + 1) begin : FLAT_PACK
            assign relu_out_flat[rf*NOUT*DATA_BITWIDTH +: NOUT*DATA_BITWIDTH] = relu_out[rf];
        end
    endgenerate

    // Variable part-select: row_select picks one row's NOUT outputs
    always @(*) begin
        psum_out = relu_out_flat[row_select * (NOUT*DATA_BITWIDTH) +: (NOUT*DATA_BITWIDTH)];
    end

endmodule
