// tb_cycles.v  -  clock counts, KeyGen -> Encaps -> Decaps round trip and tampered-c test. No vector files needed.
`timescale 1ns/1ps
module tb_cycles;
 reg clk=0; always #5 clk=~clk;
 reg rst_n=0,go=0,dv=0; reg [1:0] op=0; reg [7:0] k=0,di=0; reg [255:0] d=0,z=0,m=0;
 wire busy,rdy,ov,isek,ol,ekb,dkb; wire [7:0] od; wire [255:0] K;
 mlkem dut(.clk(clk),.rst_n(rst_n),.go(go),.op(op),.k(k),.d(d),.z(z),.m(m),.busy(busy),.din_valid(dv),.din_data(di),.din_ready(rdy),.out_valid(ov),.out_data(od),.out_is_ek(isek),.out_last(ol),.key_k(K),.ek_bad(ekb),.dk_bad(dkb));
 reg [7:0] dk[0:4095], ek[0:2047], c[0:2047]; integer nd,ne,nc,cy,kv,i,job,t; reg [255:0] Ke;
 always @(posedge clk) if(ov) begin if(job==0) begin dk[nd]=od; nd=nd+1; if(isek) begin ek[ne]=od; ne=ne+1; end end else begin c[nc]=od; nc=nc+1; end end
 task start(input integer o); begin @(negedge clk); op=o; k=kv; go=1; @(negedge clk); go=0; cy=0; end endtask
 task send(input [7:0] b); begin dv=1; di=b; while(!rdy) begin @(negedge clk); cy=cy+1; end @(negedge clk); cy=cy+1; end endtask
 task fin; begin dv=0; while(busy) begin @(negedge clk); cy=cy+1; end end endtask
 initial begin repeat(3) @(negedge clk); rst_n=1;
  for(kv=2;kv<=4;kv=kv+1) for(t=0;t<1;t=t+1) begin
   d={8{32'h1234abcd^{t[15:0],kv[15:0]}}}; z={8{32'h99^t[31:0]}}; m={8{32'hcafe0000^t[31:0]}};
   job=0; nd=0; ne=0; start(0); fin; $display("k=%0d KeyGen %0d dk=%0d",kv,cy,nd);
   job=1; nc=0; start(1); for(i=0;i<ne;i=i+1) send(ek[i]); fin; Ke=K; $display("k=%0d Encaps %0d c=%0d",kv,cy,nc);
   start(2); for(i=0;i<nd;i=i+1) send(dk[i]); for(i=0;i<nc;i=i+1) send(c[i]); fin; $display("k=%0d Decaps %0d match=%0d",kv,cy,K===Ke); i=cy; c[5]=c[5]^8'h01; start(2); begin : bad integer j; for(j=0;j<nd;j=j+1) send(dk[j]); for(j=0;j<nc;j=j+1) send(c[j]); end fin; $display("k=%0d tampered %0d differs=%0d sameclocks=%0d",kv,cy,K!==Ke,cy==i);
  end
  $finish; end
endmodule
