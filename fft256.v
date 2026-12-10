`include "fft_defs.vh"
module fft256 (
    input  wire                   clk,
    input  wire                   rst_n,
    input  wire                   start,
    input  wire                   inverse,
    output reg                    done,

    input  wire                   wr_en,
    input  wire [`LOGN-1:0]       wr_addr,
    input  wire [`DW-1:0]         wr_re, wr_im,

    input  wire [`LOGN-1:0]       rd_addr,
    output reg  [`DW-1:0]         rd_re, rd_im
);
    (* ram_style = "distributed" *) reg [`DW-1:0] mem_re [0:`N-1];
    (* ram_style = "distributed" *) reg [`DW-1:0] mem_im [0:`N-1];

    integer i;
    initial begin
        for (i = 0; i < `N; i = i + 1) begin
            mem_re[i] = 0;
            mem_im[i] = 0;
        end
    end

    wire                  wb_en    = valid_pipe[PIPE_DEPTH-1];
    wire [`LOGN-1:0]      wb_addr_a = addr_a_pipe[PIPE_DEPTH-1];
    wire [`LOGN-1:0]      wb_addr_b = addr_b_pipe[PIPE_DEPTH-1];

    always @(posedge clk) begin
        if (wr_en) begin
            mem_re[wr_addr] <= wr_re;
            mem_im[wr_addr] <= wr_im;
        end
        if (wb_en) begin
            mem_re[wb_addr_a] <= sum_re;
            mem_im[wb_addr_a] <= sum_im;
            mem_re[wb_addr_b] <= diff_re;
            mem_im[wb_addr_b] <= diff_im;
        end
        rd_re <= mem_re[rd_addr];
        rd_im <= mem_im[rd_addr];
    end

    // ---- FSM ----
    localparam IDLE=0, ISSUE=1, WAIT=2, WRITE=3, NEXT_STAGE=4, DONE_ST=5;
    reg [2:0] state;

    reg [2:0]  stage;          // 0..7
    reg [6:0]  bf_idx;         // 0..127 per stage
    reg [`LOGN-1:0] half, group_size;
    reg [`LOGN-1:0] idx_a, idx_b;
    reg [`LOGN-2:0] tw_addr;


    localparam CM_LAT = `FP_MULT_LAT + `FP_ADDSUB_LAT;  
    localparam BF_LAT = `FP_ADDSUB_LAT;                 
    localparam PIPE_DEPTH = 1 + CM_LAT + BF_LAT;        

    reg [`LOGN-1:0] addr_a_pipe [0:PIPE_DEPTH-1];
    reg [`LOGN-1:0] addr_b_pipe [0:PIPE_DEPTH-1];
    reg             valid_pipe  [0:PIPE_DEPTH-1];

    wire [`DW-1:0] tw_re, tw_im;
    reg  [`DW-1:0] tw_re_eff, tw_im_eff;

    twiddle_rom u_tw (.clk(clk), .addr(tw_addr), .w_re(tw_re), .w_im(tw_im));

    always @(*) begin
        tw_re_eff = tw_re;
        tw_im_eff = inverse ? {~tw_im[`DW-1], tw_im[`DW-2:0]} : tw_im;
    end

    wire [`DW-1:0] b_re_in = mem_re[idx_b];
    wire [`DW-1:0] b_im_in = mem_im[idx_b];
    wire [`DW-1:0] a_re_in = mem_re[idx_a];
    wire [`DW-1:0] a_im_in = mem_im[idx_a];

    wire [`DW-1:0] btw_re, btw_im;
    wire cm_out_valid;
    complex_mult u_cm (
        .clk(clk), .rst_n(rst_n), .en(state==ISSUE),
        .a_re(b_re_in), .a_im(b_im_in),
        .b_re(tw_re_eff), .b_im(tw_im_eff),
        .p_re(btw_re), .p_im(btw_im),
        .out_valid(cm_out_valid)
    );

    reg [`DW-1:0] a_re_delay [0:CM_LAT-1];
    reg [`DW-1:0] a_im_delay [0:CM_LAT-1];
    integer d;
    always @(posedge clk) begin
        a_re_delay[0] <= a_re_in;
        a_im_delay[0] <= a_im_in;
        for (d = 1; d < CM_LAT; d = d + 1) begin
            a_re_delay[d] <= a_re_delay[d-1];
            a_im_delay[d] <= a_im_delay[d-1];
        end
    end
    wire [`DW-1:0] a_re_final = a_re_delay[CM_LAT-1];
    wire [`DW-1:0] a_im_final = a_im_delay[CM_LAT-1];

    wire [`DW-1:0] sum_re, sum_im, diff_re, diff_im;
    wire bf_out_valid;
    bfly2 u_bf (
        .clk(clk), .rst_n(rst_n), .en(valid_pipe[CM_LAT]),
        .a_re(a_re_final), .a_im(a_im_final),
        .b_re(btw_re), .b_im(btw_im),
        .sum_re(sum_re), .sum_im(sum_im),
        .diff_re(diff_re), .diff_im(diff_im),
        .out_valid(bf_out_valid)
    );

    integer p;
    reg any_valid;
    always @(*) begin
        any_valid = 1'b0;
        for (p = 0; p < PIPE_DEPTH; p = p + 1) any_valid = any_valid | valid_pipe[p];
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE; stage <= 0; bf_idx <= 0; done <= 0;
            for (p = 0; p < PIPE_DEPTH; p = p + 1) valid_pipe[p] <= 0;
        end else begin
            for (p = PIPE_DEPTH-1; p > 0; p = p - 1) begin
                addr_a_pipe[p] <= addr_a_pipe[p-1];
                addr_b_pipe[p] <= addr_b_pipe[p-1];
                valid_pipe[p]  <= valid_pipe[p-1];
            end
            addr_a_pipe[0] <= idx_a;
            addr_b_pipe[0] <= idx_b;
            valid_pipe[0]  <= (state == ISSUE);

            case (state)
                IDLE: begin
                    done <= 0;
                    if (start) begin
                        state <= ISSUE; stage <= 0; bf_idx <= 0;
                    end
                end
                ISSUE: begin
                    half       = `N >> (`LOGN - stage);
                    group_size = half << 1;
                    idx_a   = (bf_idx / half) * group_size + (bf_idx % half);
                    idx_b   = idx_a + half;
                    tw_addr = (bf_idx % half) << stage;

                    if (bf_idx == (`N/2 - 1)) begin
                        bf_idx <= 0;
                        state  <= WAIT;   // drain the (now much longer) pipeline
                    end else begin
                        bf_idx <= bf_idx + 1;
                    end
                end
                WAIT: begin
                    
                    if (!any_valid) state <= NEXT_STAGE;
                end
                NEXT_STAGE: begin
                    if (stage == `LOGN-1) state <= DONE_ST;
                    else begin
                        stage <= stage + 1;
                        state <= ISSUE;
                    end
                end
                DONE_ST: begin
                    done <= 1;
                    if (!start) state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
