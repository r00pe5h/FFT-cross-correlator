`include "fft_defs.vh"
module complex_mult (
    input  wire            clk,
    input  wire            rst_n,
    input  wire            en,
    input  wire [`DW-1:0]  a_re, a_im,
    input  wire [`DW-1:0]  b_re, b_im,
    output wire [`DW-1:0]  p_re, p_im,
    output wire            out_valid
);
    localparam OP_ADD = 8'h00;
    localparam OP_SUB = 8'h01;

    wire [`DW-1:0] p_rr, p_ii, p_ri, p_ir;
    wire           v_rr, v_ii, v_ri, v_ir;

    fp_mult u_mult_rr (
        .aclk (clk),
        .s_axis_a_tvalid (en), .s_axis_a_tdata (a_re),
        .s_axis_b_tvalid (en), .s_axis_b_tdata (b_re),
        .m_axis_result_tvalid (v_rr), .m_axis_result_tdata (p_rr)
    );
    fp_mult u_mult_ii (
        .aclk (clk),
        .s_axis_a_tvalid (en), .s_axis_a_tdata (a_im),
        .s_axis_b_tvalid (en), .s_axis_b_tdata (b_im),
        .m_axis_result_tvalid (v_ii), .m_axis_result_tdata (p_ii)
    );
    fp_mult u_mult_ri (
        .aclk (clk),
        .s_axis_a_tvalid (en), .s_axis_a_tdata (a_re),
        .s_axis_b_tvalid (en), .s_axis_b_tdata (b_im),
        .m_axis_result_tvalid (v_ri), .m_axis_result_tdata (p_ri)
    );
    fp_mult u_mult_ir (
        .aclk (clk),
        .s_axis_a_tvalid (en), .s_axis_a_tdata (a_im),
        .s_axis_b_tvalid (en), .s_axis_b_tdata (b_re),
        .m_axis_result_tvalid (v_ir), .m_axis_result_tdata (p_ir)
    );
    wire mults_valid = v_rr & v_ii & v_ri & v_ir;

    wire v_re, v_im;

    fp_addsub u_re_sub (   // re = rr - ii
        .aclk (clk),
        .s_axis_a_tvalid (mults_valid), .s_axis_a_tdata (p_rr),
        .s_axis_b_tvalid (mults_valid), .s_axis_b_tdata (p_ii),
        .s_axis_operation_tvalid (mults_valid), .s_axis_operation_tdata (OP_SUB),
        .m_axis_result_tvalid (v_re), .m_axis_result_tdata (p_re)
    );
    fp_addsub u_im_add (   // im = ri + ir
        .aclk (clk),
        .s_axis_a_tvalid (mults_valid), .s_axis_a_tdata (p_ri),
        .s_axis_b_tvalid (mults_valid), .s_axis_b_tdata (p_ir),
        .s_axis_operation_tvalid (mults_valid), .s_axis_operation_tdata (OP_ADD),
        .m_axis_result_tvalid (v_im), .m_axis_result_tdata (p_im)
    );

    assign out_valid = v_re & v_im;

endmodule
