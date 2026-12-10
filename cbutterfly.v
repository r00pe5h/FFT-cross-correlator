`timescale 1ns/1ps

module cbutterfly #(
    parameter DW    = 32,   
    parameter TW    = 16,   
    parameter QFRAC = 15    
)(
    input  wire signed [DW-1:0] a_re, a_im,
    input  wire signed [DW-1:0] b_re, b_im,
    input  wire signed [TW-1:0] tw_re, tw_im,
    input  wire                 dit_mode,

    output reg  signed [DW-1:0] out1_re, out1_im,
    output reg  signed [DW-1:0] out2_re, out2_im
);

    function signed [DW-1:0] mul_re;
        input signed [DW-1:0] x_re, x_im;
        input signed [TW-1:0] w_re, w_im;
        reg   signed [DW+TW:0] p;
        begin
            p = (x_re * w_re) - (x_im * w_im);
            mul_re = (p + (1 <<< (QFRAC-1))) >>> QFRAC;
        end
    endfunction

    function signed [DW-1:0] mul_im;
        input signed [DW-1:0] x_re, x_im;
        input signed [TW-1:0] w_re, w_im;
        reg   signed [DW+TW:0] p;
        begin
            p = (x_re * w_im) + (x_im * w_re);
            mul_im = (p + (1 <<< (QFRAC-1))) >>> QFRAC;
        end
    endfunction

    reg signed [DW-1:0] diff_re, diff_im, mb_re, mb_im;

    always @(*) begin
        if (!dit_mode) begin
            diff_re = a_re - b_re;
            diff_im = a_im - b_im;
            out1_re = a_re + b_re;
            out1_im = a_im + b_im;
            out2_re = mul_re(diff_re, diff_im, tw_re, tw_im);
            out2_im = mul_im(diff_re, diff_im, tw_re, tw_im);
        end else begin
            mb_re   = mul_re(b_re, b_im, tw_re, tw_im);
            mb_im   = mul_im(b_re, b_im, tw_re, tw_im);
            out1_re = a_re + mb_re;
            out1_im = a_im + mb_im;
            out2_re = a_re - mb_re;
            out2_im = a_im - mb_im;
        end
    end

endmodule
