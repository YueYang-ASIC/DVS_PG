`timescale 1ns / 1ps

 
module accelerator_top_sv_TB;

    // 14x14 IFM (VGG16-like), zero-padded to 16x16
    localparam int DATA_BITWIDTH     = 16;
    localparam int kernel_size       = 3;
    localparam int act_size          = 9;   // = NOUT + kernel_size - 1 = 7 + 2
    localparam int NOUT              = act_size - kernel_size + 1;  // = 7

    localparam int I_W               = 4;
    localparam int J_W               = 4;

    localparam int IFM_H             = 16;  // 14x14 plus a 1-pixel zero border
    localparam int IFM_W             = 16;

    // GLB address widths, passed to top
    localparam int IACT_ADDR_W       = $clog2(IFM_H * IFM_W + 1);           // = 9
    localparam int WGHT_ADDR_W       = $clog2(kernel_size * kernel_size + 1); // = 4
    localparam int ROW_SEL_W         = 4;

    localparam int IACT_SIZE         = IFM_H * IFM_W;              // = 256
    localparam int WGHT_SIZE         = kernel_size * kernel_size;   // = 9

    // OFM and tiling, used for the GLB psum readback
    localparam int OFM_H       = IFM_H - kernel_size + 1;           // 14
    localparam int OFM_W       = IFM_W - kernel_size + 1;           // 14
    localparam int TILES_H     = (OFM_H + NOUT - 1) / NOUT;        // 2
    localparam int COL_TILES   = (OFM_W + NOUT - 1) / NOUT;        // 2
    localparam int PSUM_ADDR_W = $clog2(TILES_H * NOUT * COL_TILES + 1); // 5

    logic                                 clk;
    logic                                 rst_n;
    logic                                 start_ext;
    logic                                 read_done;
    logic                                 cluster_compute_done;
    // GLB psum readback ports
    logic                                 read_req_psum;
    logic [PSUM_ADDR_W-1:0]              raddr_psum;
    logic signed [NOUT*DATA_BITWIDTH-1:0] psum_from_glb;
    // External GLB write ports
    logic                                 we_iact_ext;
    logic [IACT_ADDR_W-1:0]              waddr_iact_ext;
    logic signed [DATA_BITWIDTH-1:0]     wdata_iact_ext;
    logic                                 we_wght_ext;
    logic [WGHT_ADDR_W-1:0]              waddr_wght_ext;
    logic signed [DATA_BITWIDTH-1:0]     wdata_wght_ext;
    // The per-PE rail select is internal to top; it is observed through
    // dut.ctrl.pe_hi_en / dut.ctrl.pe_med_en ({11} = OFF).

    logic signed [DATA_BITWIDTH-1:0] iact_init [0:IACT_SIZE-1];
    logic signed [DATA_BITWIDTH-1:0] wght_init [0:WGHT_SIZE-1];

    int k;
    int j;
    int row;

    top #(
        .DATA_BITWIDTH (DATA_BITWIDTH),
        .kernel_size   (kernel_size),
        .act_size      (act_size),
        .I_W           (I_W),
        .J_W           (J_W),
        .IFM_H         (IFM_H),
        .IFM_W         (IFM_W),
        .IACT_ADDR_W   (IACT_ADDR_W),
        .WGHT_ADDR_W   (WGHT_ADDR_W),
        .PSUM_ADDR_W   (PSUM_ADDR_W)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .start_ext      (start_ext),
        .read_done      (read_done),
        .cluster_compute_done (cluster_compute_done),
        .read_req_psum  (read_req_psum),
        .raddr_psum     (raddr_psum),
        .psum_from_glb  (psum_from_glb),
        .we_iact_ext    (we_iact_ext),
        .waddr_iact_ext (waddr_iact_ext),
        .wdata_iact_ext (wdata_iact_ext),
        .we_wght_ext    (we_wght_ext),
        .waddr_wght_ext (waddr_wght_ext),
        .wdata_wght_ext (wdata_wght_ext)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Rail-select monitor: prints pe_hi_en / pe_med_en once each time the
    // control unit enters VOLT_SETTLE (state 4'd8), i.e. once per tile pass.
    logic dvs_logged;
    always @(posedge clk) begin
        if (!rst_n)
            dvs_logged <= 1'b0;
        else if (dut.ctrl.state == 4'd8 && !dvs_logged) begin
            $display("[DVS] VOLT_SETTLE tile_r=%0d  col_tile=%0d "  ,
                     dut.ctrl.tile_r, dut.ctrl.col_tile_cnt );
 $display(" pe_hi_en=0x%013x   pe_med_en=0x%013x", 
                     dut.ctrl.pe_hi_en, dut.ctrl.pe_med_en); 
            dvs_logged <= 1'b1;
        end else if (dut.ctrl.state != 4'd8)
            dvs_logged <= 1'b0;
    end
 
    // Print the full OFM, read from the GLB psum bank through the top-level
    // read port. psum address = (tile_r*NOUT + local_row)*COL_TILES + col_tile.
    task automatic display_ofm_from_glb();
        logic signed [NOUT*DATA_BITWIDTH-1:0] word;
        int t_r, l_row, addr, ct;

        $display("Full %0dx%0d OFM from GLB psum_mem (port readback):", OFM_H, OFM_W);

        for (row = 0; row < OFM_H; row++) begin
            t_r   = row / NOUT;
            l_row = row % NOUT;

            $write("Row %2d: ", row);
            for (ct = 0; ct < COL_TILES; ct++) begin
                addr          = (t_r * NOUT + l_row) * COL_TILES + ct;
                read_req_psum = 1;
                raddr_psum    = PSUM_ADDR_W'(addr);
                @(posedge clk);
                @(posedge clk); 
                read_req_psum = 0;
                word          = psum_from_glb;
                if (ct > 0) $write("| ");
                for (j = 0; j < NOUT; j++)
                    $write("%5d ", signed'(word[j*DATA_BITWIDTH +: DATA_BITWIDTH]));
            end
            $display("");
        end
    endtask
 

    initial begin

    $dumpfile("accelerator_top_tb.vcd");
    $dumpvars(0, accelerator_top_sv_TB);
  
        $display("-------------------------------------");
        $display("Accelerator Top-Level Testbench");
        $display("Physical PE array: 7x7 (fixed) -- VGG16-flavor 14x14 IFM test");
        $display("kernel_size=%0d  act_size=%0d  NOUT=%0d  padded IFM=%0dx%0d",
                 kernel_size, act_size, NOUT, IFM_H, IFM_W);
        $display("OFM=%0dx%0d  TILES_H=%0d  COL_TILES=%0d  (4 tile passes total)",
                 OFM_H, OFM_W, TILES_H, COL_TILES);
        $display("Active PEs: i<NOUT=%0d rows, j<kernel_size=%0d cols -> %0d/%0d PEs active",
                 NOUT, kernel_size, NOUT*kernel_size, 49);
        $display("(DVS OFF state {11} gates inactive columns automatically)");
        $display("-------------------------------------");

        rst_n          = 0;
        start_ext      = 0;
        read_req_psum  = 0;
        raddr_psum     = '0;
        we_iact_ext    = 0;
        waddr_iact_ext = '0;
        wdata_iact_ext = '0;
        we_wght_ext    = 0;
        waddr_wght_ext = '0;
        wdata_wght_ext = '0;

        // Irregular 3x3 kernel
        // Layout: wght[j*kernel_size + k] = W_j[k], j=kernel_row (0..2), k=tap (0..2)
        wght_init[0] =  3; wght_init[1] = -1; wght_init[2] =  2;  // row 0: [ 3, -1,  2]
        wght_init[3] = -4; wght_init[4] =  1; wght_init[5] = -2;  // row 1: [-4,  1, -2]
        wght_init[6] =  5; wght_init[7] = -3; wght_init[8] =  1;  // row 2: [ 5, -3,  1]

        // IFM: 16x16 zero-padded; inner 14x14: inner[r][c] = (r*5 + c*3 + 7) % 31 - 15
        // (r, c are 0-indexed inner IFM coordinates; values range -15..15)
        for (k = 0; k < IACT_SIZE; k++) iact_init[k] = '0;
        for (row = 0; row < 14; row++) begin
            for (j = 0; j < 14; j++) begin
                iact_init[(row+1)*IFM_W + (j+1)] = (row * 5 + j * 3 + 7) % 31 - 15;
            end
        end

        #20;
        rst_n = 1;

        $display("Writing iact (16x16 padded IFM) to GLB...");
        for (k = 0; k < IACT_SIZE; k++) begin
            we_iact_ext    = 1'b1;
            waddr_iact_ext = IACT_ADDR_W'(k);
            wdata_iact_ext = iact_init[k];
            @(posedge clk); #1;   // change inputs after the edge, not at it
        end
        we_iact_ext    = 0;
        waddr_iact_ext = '0;
        wdata_iact_ext = '0;

        $display("Writing wght (irregular 3x3) to GLB...");
        for (k = 0; k < WGHT_SIZE; k++) begin
            we_wght_ext    = 1'b1;
            waddr_wght_ext = WGHT_ADDR_W'(k);
            wdata_wght_ext = wght_init[k];
            @(posedge clk); #1;   // change inputs after the edge, not at it
        end
        we_wght_ext    = 0;
        waddr_wght_ext = '0;
        wdata_wght_ext = '0;

        $display("GLB write complete.");

        #1;
        $display("Physical array: 7x7 PEs instantiated.");
        $display("kernel_size=%0d, NOUT=%0d, active PEs=%0d/%0d (j>=kernel_size gated OFF by DVS {11})",
                 kernel_size, NOUT, NOUT*kernel_size, 49);
        $display("COL_TILES=%0d (column-tile passes per spatial tile)", dut.ctrl.COL_TILES);
        $display("pe_hi_en=0x%013x  pe_med_en=0x%013x (reset state: OFF_MASK only, no active data yet)",
                 dut.ctrl.pe_hi_en, dut.ctrl.pe_med_en);
        #19;

        $display("Starting accelerator (4 tile passes: TILES_H=2 x COL_TILES=2)...");
        start_ext = 1;
        @(posedge clk);
        #1 start_ext = 0;   // hold past the clock edge so the pulse is sampled in every simulator

        // Wait for read_done (asserted after all 4 tile passes are written to GLB)
        @(posedge read_done);
        @(posedge clk);

        $display("-------------------------------------");
        $display("Output (14x14 OFM, irregular 3x3 filter):");
        $display("  Cols:  c0     c1     c2     c3     c4     c5     c6   | c7     c8     c9    c10    c11    c12    c13");
         display_ofm_from_glb();
        $display("  --- tile_r=0 = rows 0-6; tile_r=1 = rows 7-13 ---");
        $display("-------------------------------------");

        #20;
        $display("Simulation Complete");
        
    	$dumpoff;
        $finish;
    end

endmodule
