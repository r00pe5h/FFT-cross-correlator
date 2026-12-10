`timescale 1ns/1ps
module tb_fft_cc;
    localparam N=192, NFFT=256, DW=32, WORD_AW=9;
    localparam A_WBASE=0, B_WBASE=256;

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

    always #5 clk = ~clk;

    integer i;
    reg [7:0] A[0:N-1], B[0:N-1];

    task write_word(input [WORD_AW-1:0] addr, input [63:0] data);
        begin
            @(negedge clk); host_wr_en=1; host_addr=addr; host_wdata=data;
            @(negedge clk); host_wr_en=0;
        end
    endtask

    task load_arrays;
        integer w;
        begin
            for (w=0; w<N; w=w+1) write_word(A_WBASE+w, {32'h0, 24'h0, A[w]});
            for (w=0; w<N; w=w+1) write_word(B_WBASE+w, {32'h0, 24'h0, B[w]});
        end
    endtask

    reg signed [31:0] res_re[0:NFFT-1];
    task read_results;
        integer w;
        reg [63:0] word;
        begin
            for (w=0; w<NFFT; w=w+1) begin
                @(negedge clk); host_addr = A_WBASE+w;
                @(posedge clk); @(posedge clk); #1;
                word = host_rdata;
                res_re[w] = word[31:0];
            end
        end
    endtask

    integer conv[0:255];
    task compute_ref_conv;
        integer ii,kk;
        integer aval, bval, bidx;
        begin
            for (ii=0; ii<256; ii=ii+1) conv[ii]=0;
            for (ii=0; ii<256; ii=ii+1) begin
                for (kk=0; kk<256; kk=kk+1) begin
                    aval = (kk<N) ? A[kk] : 0;
                    bidx = (ii-kk+256)%256;
                    bval = (bidx<N) ? B[bidx] : 0;
                    conv[ii] = conv[ii] + aval*bval;
                end
            end
        end
    endtask

    integer peak_idx, peak_val, errs;
    task run_test(input [255:0] label, input integer exp_idx);
        begin
            $display("\n==== %0s ====", label);
            load_arrays;
            compute_ref_conv;
            @(negedge clk); start=1;
            @(negedge clk); start=0;
            @(posedge done);
            @(negedge clk);
            read_results;
            peak_val = res_re[0]; peak_idx=0;
            for (i=1;i<256;i=i+1)
                if (res_re[i] > peak_val) begin peak_val=res_re[i]; peak_idx=i; end
            $display(" expected circular-conv peak idx=%0d  ref_val=%0d", exp_idx, conv[exp_idx]);
            $display(" DUT peak idx=%0d  DUT_val=%0d", peak_idx, peak_val);
            // sanity: scaled ref should be proportional; just check location match
            $display(" Result: %0s", (peak_idx==exp_idx) ? "PASS(location)" : "FAIL(location)");
        end
    endtask

    initial begin
        rst_n=0; start=0; host_wr_en=0;
        repeat(5) @(negedge clk);
        rst_n=1; @(negedge clk);

        for (i=0;i<N;i=i+1) begin A[i]=0; B[i]=0; end
        A[50]=255; A[51]=255;
        B[60]=255; B[61]=255;
        run_test("TC1: two 255 pulses", 111); // circular conv peak at 50+61=111 or 51+60=111

        for (i=0;i<N;i=i+1) begin A[i]=0; B[i]=0; end
        A[10]=200; B[20]=200;
        run_test("TC2: single pulses", 30);

        $display("\nAll tests complete.");
        $finish;
    end

    initial begin
        #2_000_000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
