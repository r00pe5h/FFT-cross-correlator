`timescale 1ns/1ps
module tb_full_check;
    localparam N=192, NFFT=256, WORD_AW=9;
    reg clk=0, rst_n=0, start=0;
    wire busy, done;
    reg host_wr_en=0;
    reg [WORD_AW-1:0] host_addr=0;
    reg [63:0] host_wdata=0;
    wire [63:0] host_rdata;
    fft_cross_correlator #(.N(N)) dut(
        .clk(clk), .rst_n(rst_n), .start(start), .busy(busy), .done(done),
        .host_wr_en(host_wr_en), .host_addr(host_addr),
        .host_wdata(host_wdata), .host_rdata(host_rdata)
    );
    always #5 clk=~clk;
    integer i;
    reg [7:0] A[0:N-1], B[0:N-1];
    task write_word(input [WORD_AW-1:0] addr, input [63:0] data);
        begin @(negedge clk); host_wr_en=1; host_addr=addr; host_wdata=data; @(negedge clk); host_wr_en=0; end
    endtask
    task load_arrays;
        integer w; begin
            for (w=0;w<N;w=w+1) write_word(w, {32'h0,24'h0,A[w]});
            for (w=0;w<N;w=w+1) write_word(256+w, {32'h0,24'h0,B[w]});
        end
    endtask
    reg signed [31:0] res_re[0:255];
    task read_results;
        integer w; reg [63:0] word; begin
            for (w=0;w<256;w=w+1) begin
                @(negedge clk); host_addr=w;
                @(posedge clk); @(posedge clk); #1;
                word=host_rdata; res_re[w]=word[31:0];
            end
        end
    endtask
    integer conv[0:255];
    task compute_ref;
        integer ii,kk,ai,bi; begin
            for (ii=0;ii<256;ii=ii+1) conv[ii]=0;
            for (ii=0;ii<256;ii=ii+1)
                for (kk=0;kk<256;kk=kk+1) begin
                    ai = (kk<N) ? A[kk] : 0;
                    bi = (((ii-kk+256)%256)<N) ? B[(ii-kk+256)%256] : 0;
                    conv[ii] = conv[ii] + ai*bi;
                end
        end
    endtask
    integer maxerr, worst_idx, e;
    initial begin
        rst_n=0; repeat(5) @(negedge clk); rst_n=1; @(negedge clk);
        // pseudo-random-ish arrays
        for (i=0;i<N;i=i+1) begin A[i]=(i*37+11)%256; B[i]=(i*53+7)%199; end
        load_arrays; compute_ref;
        @(negedge clk); start=1; @(negedge clk); start=0;
        @(posedge done); @(negedge clk);
        read_results;
        maxerr=0; worst_idx=0;
        for (i=0;i<256;i=i+1) begin
            e = res_re[i]-conv[i]; if (e<0) e=-e;
            if (e>maxerr) begin maxerr=e; worst_idx=i; end
        end
        $display("Full-array check: maxerr=%0d at idx=%0d (ref=%0d dut=%0d)", maxerr, worst_idx, conv[worst_idx], res_re[worst_idx]);
        $display("Sample compare idx0..5:");
        for (i=0;i<6;i=i+1) $display(" idx=%0d ref=%0d dut=%0d", i, conv[i], res_re[i]);
        $finish;
    end
    initial begin #3_000_000; $display("TIMEOUT"); $finish; end
endmodule
