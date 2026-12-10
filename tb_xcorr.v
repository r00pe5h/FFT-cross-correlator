`timescale 1ns/1ps
`include "fft_defs.vh"
module tb_xcorr;
    reg clk = 0, rst_n = 0, start = 0;
    reg wr_en_x = 0, wr_en_y = 0;
    reg [`LOGN-1:0] wr_addr = 0;
    reg [`DW-1:0] wr_re = 0, wr_im = 0;   
    wire done;
    reg [`LOGN-1:0] rd_addr = 0;
    wire [`DW-1:0] rd_re, rd_im;

    always #5 clk = ~clk;   // 100 MHz

    xcorr_top dut (
        .clk(clk), .rst_n(rst_n), .start(start),
        .wr_en_x(wr_en_x), .wr_en_y(wr_en_y),
        .wr_addr(wr_addr), .wr_re(wr_re), .wr_im(wr_im),
        .done(done), .rd_addr(rd_addr), .rd_re(rd_re), .rd_im(rd_im)
    );

    shortreal ramp_val;

    integer i;
    initial begin
        rst_n = 0;
        #20 rst_n = 1;
        for (i = 0; i < `N; i = i + 1) begin
            @(posedge clk);
            wr_en_x = 1; wr_en_y = 1;
            wr_addr = i[`LOGN-1:0];
            ramp_val = i;
            wr_re = $shortrealtobits(ramp_val);
            wr_im = $shortrealtobits(0.0);
        end
        @(posedge clk); wr_en_x = 0; wr_en_y = 0;

        @(posedge clk); start = 1;
        @(posedge clk); start = 0;
        wait (done);
        $display("Cross-correlation done at %0t", $time);
        #50 $finish;
    end
endmodule
