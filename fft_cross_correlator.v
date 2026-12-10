`timescale 1ns/1ps

module fft_cross_correlator #(
    parameter N          = 192,   
    parameter NFFT       = 256,   
    parameter DW          = 48,   
    parameter TW          = 16,   
    parameter WORD_AW     = 9,    
    parameter A_WBASE     = 0,    
    parameter B_WBASE     = 256,  
    parameter MULT_SHIFT  = 0     
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,
    output reg                   busy,
    output reg                   done,

    input  wire                  host_wr_en,
    input  wire [WORD_AW-1:0]    host_addr,
    input  wire [63:0]           host_wdata,
    output reg  [63:0]           host_rdata
);

    localparam RES_WBASE = A_WBASE;  

    reg signed [DW-1:0] buf_a_re [0:NFFT-1];
    reg signed [DW-1:0] buf_a_im [0:NFFT-1];
    reg signed [DW-1:0] buf_b_re [0:NFFT-1];
    reg signed [DW-1:0] buf_b_im [0:NFFT-1];
    reg signed [DW-1:0] scr_re   [0:NFFT-1];
    reg signed [DW-1:0] scr_im   [0:NFFT-1];

    integer ci;


    wire is_a = (host_addr >= A_WBASE) && (host_addr < A_WBASE + NFFT);
    wire is_b = (host_addr >= B_WBASE) && (host_addr < B_WBASE + NFFT);
    wire [WORD_AW-1:0] a_off = host_addr - A_WBASE[WORD_AW-1:0];
    wire [WORD_AW-1:0] b_off = host_addr - B_WBASE[WORD_AW-1:0];

    wire host_wr = !busy && host_wr_en;

    reg is_a_d, is_b_d;
    reg [31:0] rd_a_re_d, rd_a_im_d, rd_b_re_d, rd_b_im_d;

    always @(posedge clk) begin
        if (host_wr && is_a) begin
            buf_a_re[a_off] <= {{(DW-32){host_wdata[31]}}, host_wdata[31:0]};
            buf_a_im[a_off] <= {{(DW-32){host_wdata[63]}}, host_wdata[63:32]};
        end
        if (host_wr && is_b) begin
            buf_b_re[b_off] <= {{(DW-32){host_wdata[31]}}, host_wdata[31:0]};
            buf_b_im[b_off] <= {{(DW-32){host_wdata[63]}}, host_wdata[63:32]};
        end
        is_a_d    <= is_a;
        is_b_d    <= is_b;
        rd_a_re_d <= buf_a_re[a_off][31:0];
        rd_a_im_d <= buf_a_im[a_off][31:0];
        rd_b_re_d <= buf_b_re[b_off][31:0];
        rd_b_im_d <= buf_b_im[b_off][31:0];
    end

    always @(*) begin
        if (is_a_d)      host_rdata = {rd_a_im_d, rd_a_re_d};
        else if (is_b_d) host_rdata = {rd_b_im_d, rd_b_re_d};
        else             host_rdata = 64'h0;
    end

    // -------------------------------------------------------------------
    // FSM
    // -------------------------------------------------------------------
    localparam S_IDLE  = 4'd0,
               S_CLEAR = 4'd1,
               S_FFTA  = 4'd2,
               S_FFTB  = 4'd3,
               S_MULT  = 4'd4,
               S_IFFT  = 4'd5,
               S_SCALE = 4'd6,
               S_DONE  = 4'd7;

    reg [3:0]  state;
    reg [8:0]  clr_idx;
    reg [8:0]  mul_idx;
    reg [8:0]  scl_idx;
    reg        active_buf;   
    reg        dit_mode;     
    reg [2:0] stage_no;
    reg [7:0] bfy_cnt;

    wire [2:0] le2_log = dit_mode ? stage_no : (3'd7 - stage_no);
    wire [7:0] le2     = 8'd1 << le2_log;
    wire [7:0] i_idx    = bfy_cnt & (le2 - 8'd1);
    wire [7:0] blk      = bfy_cnt >> le2_log;
    wire [3:0] le2_log_p1 = {1'b0, le2_log} + 4'd1;   // 1..8, needs 4 bits
    wire [8:0] j_base   = blk << le2_log_p1;
    wire [8:0] idx1     = j_base + i_idx;
    wire [8:0] idx2     = idx1 + le2;

    wire [2:0] k_shift  = dit_mode ? (3'd7 - stage_no) : stage_no;
    wire [7:0] k_full   = i_idx << k_shift;
    wire [6:0] tw_k     = k_full[6:0];

    wire signed [TW-1:0] tw_cos, tw_sin_raw;
    wire signed [TW-1:0] tw_sin = dit_mode ? -tw_sin_raw : tw_sin_raw;

    twiddle_rom u_twiddle (.k(tw_k), .cos_o(tw_cos), .sin_o(tw_sin_raw));


    wire use_scratch_src = stage_no[0];
    wire dst_is_scratch  = ~stage_no[0];

    wire signed [DW-1:0] a_re_rd = use_scratch_src ? scr_re[idx1] :
                                    (active_buf ? buf_b_re[idx1] : buf_a_re[idx1]);
    wire signed [DW-1:0] a_im_rd = use_scratch_src ? scr_im[idx1] :
                                    (active_buf ? buf_b_im[idx1] : buf_a_im[idx1]);
    wire signed [DW-1:0] b_re_rd = use_scratch_src ? scr_re[idx2] :
                                    (active_buf ? buf_b_re[idx2] : buf_a_re[idx2]);
    wire signed [DW-1:0] b_im_rd = use_scratch_src ? scr_im[idx2] :
                                    (active_buf ? buf_b_im[idx2] : buf_a_im[idx2]);

    wire signed [DW-1:0] bfy_out1_re, bfy_out1_im, bfy_out2_re, bfy_out2_im;

    cbutterfly #(.DW(DW), .TW(TW)) u_bfy (
        .a_re(a_re_rd), .a_im(a_im_rd),
        .b_re(b_re_rd), .b_im(b_im_rd),
        .tw_re(tw_cos), .tw_im(tw_sin),
        .dit_mode(dit_mode),
        .out1_re(bfy_out1_re), .out1_im(bfy_out1_im),
        .out2_re(bfy_out2_re), .out2_im(bfy_out2_im)
    );

    wire fft_running = (state == S_FFTA) || (state == S_FFTB) || (state == S_IFFT);
    wire last_bfy_of_stage = (bfy_cnt == 8'd127);
    wire last_stage        = (stage_no == 3'd7);

    function signed [DW-1:0] cm_re;
        input signed [DW-1:0] xr, xi, yr, yi;
        reg   signed [2*DW:0] p;
        begin
            p    = (xr*yr) - (xi*yi);
            cm_re = (MULT_SHIFT == 0) ? p :
                    (p + (1 <<< (MULT_SHIFT-1))) >>> MULT_SHIFT;
        end
    endfunction
    function signed [DW-1:0] cm_im;
        input signed [DW-1:0] xr, xi, yr, yi;
        reg   signed [2*DW:0] p;
        begin
            p    = (xr*yi) + (xi*yr);
            cm_im = (MULT_SHIFT == 0) ? p :
                    (p + (1 <<< (MULT_SHIFT-1))) >>> MULT_SHIFT;
        end
    endfunction

    // -------------------------------------------------------------------
    // Main sequential process
    // -------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            busy       <= 1'b0;
            done       <= 1'b0;
            clr_idx    <= 9'd0;
            mul_idx    <= 9'd0;
            scl_idx    <= 9'd0;
            stage_no   <= 3'd0;
            bfy_cnt    <= 8'd0;
            active_buf <= 1'b0;
            dit_mode   <= 1'b0;
        end else begin
            done <= 1'b0;

            case (state)
            S_IDLE: begin
                busy <= 1'b0;
                if (start) begin
                    busy    <= 1'b1;
                    clr_idx <= N[8:0];  
                    state   <= S_CLEAR;
                end
            end

     	        S_CLEAR: begin
                buf_a_re[clr_idx] <= {DW{1'b0}};
                buf_a_im[clr_idx] <= {DW{1'b0}};
                buf_b_re[clr_idx] <= {DW{1'b0}};
                buf_b_im[clr_idx] <= {DW{1'b0}};
                if (clr_idx == NFFT-1) begin
                    stage_no   <= 3'd0;
                    bfy_cnt    <= 8'd0;
                    active_buf <= 1'b0;   // target buf_a
                    dit_mode   <= 1'b0;   // forward FFT
                    state      <= S_FFTA;
                end else begin
                    clr_idx <= clr_idx + 9'd1;
                end
            end

     
            S_FFTA, S_FFTB, S_IFFT: begin
                
                if (dst_is_scratch) begin
                    scr_re[idx1] <= bfy_out1_re; scr_im[idx1] <= bfy_out1_im;
                    scr_re[idx2] <= bfy_out2_re; scr_im[idx2] <= bfy_out2_im;
                end else if (active_buf) begin
                    buf_b_re[idx1] <= bfy_out1_re; buf_b_im[idx1] <= bfy_out1_im;
                    buf_b_re[idx2] <= bfy_out2_re; buf_b_im[idx2] <= bfy_out2_im;
                end else begin
                    buf_a_re[idx1] <= bfy_out1_re; buf_a_im[idx1] <= bfy_out1_im;
                    buf_a_re[idx2] <= bfy_out2_re; buf_a_im[idx2] <= bfy_out2_im;
                end

                if (last_bfy_of_stage) begin
                    bfy_cnt <= 8'd0;
                    if (last_stage) begin
                        stage_no <= 3'd0;
                        case (state)
                        S_FFTA: begin
                            active_buf <= 1'b1;  
                            state      <= S_FFTB;
                        end
                        S_FFTB: begin
                            mul_idx <= 9'd0;
                            state   <= S_MULT;
                        end
                        S_IFFT: begin
                            scl_idx <= 9'd0;
                            state   <= S_SCALE;
                        end
                        endcase
                    end else begin
                        stage_no <= stage_no + 3'd1;
                    end
                end else begin
                    bfy_cnt <= bfy_cnt + 8'd1;
                end
            end
            S_MULT: begin
                buf_a_re[mul_idx] <= cm_re(buf_a_re[mul_idx], buf_a_im[mul_idx],
                                            buf_b_re[mul_idx], buf_b_im[mul_idx]);
                buf_a_im[mul_idx] <= cm_im(buf_a_re[mul_idx], buf_a_im[mul_idx],
                                            buf_b_re[mul_idx], buf_b_im[mul_idx]);
                if (mul_idx == NFFT-1) begin
                    stage_no   <= 3'd0;
                    bfy_cnt    <= 8'd0;
                    active_buf <= 1'b0;   
                    dit_mode   <= 1'b1;   
                    state      <= S_IFFT;
                end else begin
                    mul_idx <= mul_idx + 9'd1;
                end
            end
            S_SCALE: begin
                buf_a_re[scl_idx] <= (buf_a_re[scl_idx] + (1 <<< 7)) >>> 8;
                buf_a_im[scl_idx] <= (buf_a_im[scl_idx] + (1 <<< 7)) >>> 8;
                if (scl_idx == NFFT-1)
                    state <= S_DONE;
                else
                    scl_idx <= scl_idx + 9'd1;
            end

            S_DONE: begin
                busy  <= 1'b0;
                done  <= 1'b1;
                state <= S_IDLE;
            end

            default: state <= S_IDLE;
            endcase
        end
    end

endmodule
