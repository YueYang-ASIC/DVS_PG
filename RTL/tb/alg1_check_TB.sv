`timescale 1ns/1ps
 module alg1_check_TB;
  localparam K=3, NOUT=7, A=9, HI=10, LO=5;
  reg clk=0, rst_n=1;
  wire [48:0] hi_s, med_s, pg; wire [48:0] hi = hi_s | pg, med = med_s | pg;   // encoding as seen by each PE (pe_pg_en ORed in, as in the cluster)
  control_unit dut(.clk(clk), .rst_n(rst_n), .start_ext(1'b0), .cluster_compute_done(1'b0),
                   .psum_out('0), .act_data_in('0), .wght_data_in('0), .pe_hi_en(hi_s), .pe_med_en(med_s), .pe_pg_en(pg));
  integer t,i,j,o,k,d,e,nz,err=0,n_off=0,n_zero_active=0,chk=0; reg ehi, emed, win; integer dens;
  initial begin
    for (t=0;t<2000;t=t+1) begin
      dens = $urandom_range(0,100);
      for (d=0;d<A;d=d+1) for (e=0;e<A;e=e+1) dut.diag_elem_nz[d][e] = ($urandom_range(0,99) < dens);
      for (j=0;j<K;j=j+1) for (k=0;k<K;k=k+1) dut.wgt_tap_nz[j][k] = ($urandom_range(0,99) < 70);
      if (t%50==0) for (e=0;e<A;e=e+1) dut.diag_elem_nz[t%A][e] = 0;   // force some all-zero diagonals
      win = (t%4!=0); dut.state = win ? ((t%4==1)?4'd8:(t%4==2)?4'd3:4'd4) : ((t%8==0)?4'd2:4'd1);
      #1;
      for (i=0;i<7;i=i+1) for (j=0;j<7;j=j+1) begin
        nz=0;
        if (j<K) for (o=0;o<NOUT;o=o+1) for (k=0;k<K;k=k+1) if (dut.diag_elem_nz[i+j][o+k] && dut.wgt_tap_nz[j][k]) nz=nz+1;
        if (j>=K || (win && nz==0))      begin ehi=1; emed=1; n_off=n_off+1; if (j<K) n_zero_active=n_zero_active+1; end
        else if (nz>HI)         begin ehi=1; emed=0; end
        else if (nz>=LO)        begin ehi=0; emed=1; end
        else                    begin ehi=0; emed=0; end
        chk=chk+1;
        if (hi[i*7+j]!==ehi || med[i*7+j]!==emed) begin err=err+1; if (err<5) $display("MISMATCH t=%0d PE(%0d,%0d) nz=%0d got %b%b exp %b%b",t,i,j,nz,hi[i*7+j],med[i*7+j],ehi,emed); end
      end
    end
    $display("ALG1 CHECK: %0d PE decisions, %0d active-column PEs gated for nz==0 inside the gating window, %0d mismatches", chk, n_zero_active, err);
    $finish;
  end
endmodule
