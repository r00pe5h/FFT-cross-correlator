module bfly2 (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  en,
    input  wire [`DW-1:0]        a_re, a_im,
    input  wire [`DW-1:0]        b_re, b_im,
    output wire [`DW-1:0]        sum_re, sum_im,
    output wire [`DW-1:0]        diff_re, diff_im,
    output wire                  out_valid   
);
    localparam OP_ADD = 8'h00;
    localparam OP_SUB = 8'h01;

    wire sum_valid_re, sum_valid_im, diff_valid_re, diff_valid_im;

    fp_addsub u_add_re (
        .aclk                  (clk),
        .s_axis_a_tvalid       (en),
        .s_axis_a_tdata        (a_re),
        .s_axis_b_tvalid       (en),
        .s_axis_b_tdata        (b_re),
        .s_axis_operation_tvalid (en),
        .s_axis_operation_tdata  (OP_ADD),
        .m_axis_result_tvalid  (sum_valid_re),
        .m_axis_result_tdata   (sum_re)
    );

    fp_addsub u_add_im (
        .aclk                  (clk),
        .s_axis_a_tvalid       (en),
        .s_axis_a_tdata        (a_im),
        .s_axis_b_tvalid       (en),
        .s_axis_b_tdata        (b_im),
        .s_axis_operation_tvalid (en),
        .s_axis_operation_tdata  (OP_ADD),
        .m_axis_result_tvalid  (sum_valid_im),
        .m_axis_result_tdata   (sum_im)
    );

    fp_addsub u_sub_re (
        .aclk                  (clk),
        .s_axis_a_tvalid       (en),
        .s_axis_a_tdata        (a_re),
        .s_axis_b_tvalid       (en),
        .s_axis_b_tdata        (b_re),
        .s_axis_operation_tvalid (en),
        .s_axis_operation_tdata  (OP_SUB),
        .m_axis_result_tvalid  (diff_valid_re),
        .m_axis_result_tdata   (diff_re)
    );

    fp_addsub u_sub_im (
        .aclk                  (clk),
        .s_axis_a_tvalid       (en),
        .s_axis_a_tdata        (a_im),
        .s_axis_b_tvalid       (en),
        .s_axis_b_tdata        (b_im),
        .s_axis_operation_tvalid (en),
        .s_axis_operation_tdata  (OP_SUB),
        .m_axis_result_tvalid  (diff_valid_im),
        .m_axis_result_tdata   (diff_im)
    );

endmodule
