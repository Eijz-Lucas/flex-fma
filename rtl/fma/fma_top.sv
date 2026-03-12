// Perform floating-point arithmetic: A * B + C
// Support different modes and rounding modes
module fma_top import fpu_pkg::*; (
    input  logic            clk,
    input  logic            rst_n,

    input  logic [3:0]      mode,
    input  logic [1:0]      round_mode,

    input  logic            valid_in,
    output logic            ready_in,

    input  logic [31:0]     a,
    input  logic [31:0]     b,
    input  logic [31:0]     c,

    output logic            valid_out,
    input  logic            ready_out,

    output logic [31:0]     result,
    output logic [3:0]      overflow,
    output logic [3:0]      underflow,
    output logic [3:0]      inexact,
    output logic [3:0]      invalid
);

    logic [4:0] pipeline_valid;
    logic [4:0] pipeline_ready;

    assign pipeline_valid[0] = valid_in;
    assign ready_in = pipeline_ready[0];
    assign valid_out = pipeline_valid[4];
    assign pipeline_ready[4] = ready_out;

    /******************************* Stage 1 *******************************/
    // Note for multiple fp32 mode:
    // In multiple fp32 mode, each input generates 2 outputs for the next stage, low bit & high bit.
    // So the input will be stalled until low bit is transfered.

    // 0: low 12-bit, 1: high 12-bit
    logic           fp32_high;
    
    logic [2:0]     c_dtype;
    logic [2:0]     ab_dtype;
    logic [3:0]     a_nan, b_nan, c_nan;
    logic [3:0]     a_inf, b_inf, c_inf;
    logic           mix, fp;
    logic [31:0]    a_mant, b_mant, c_mant;
    logic [19:0]    a_exp, b_exp, c_exp;
    logic [3:0]     a_sign, b_sign, c_sign;
    logic [3:0]     a_zero, b_zero;

    logic [17:0]    pp_0_s0 [0:3];
    logic [24:0]    pp_1_s0 [0:3];

    logic [27:0]    postalign_exp;
    logic [27:0]    shift_amount_a;
    logic [27:0]    shift_amount_prod;
    logic [3:0]     lshift_stop_a;
    logic [3:0]     rshift_stop_a;
    logic [3:0]     rshift_stop_prod;

    logic [3:0]     mode_s1;
    logic [1:0]     round_mode_s1;
    logic           fp32_high_s1;

    logic [2:0]     c_dtype_s1;
    logic [2:0]     ab_dtype_s1;
    logic [3:0]     a_nan_s1, b_nan_s1, c_nan_s1;
    logic [3:0]     a_inf_s1, b_inf_s1, c_inf_s1;
    logic           mix_s1, fp_s1;
    logic [31:0]    c_mant_s1;
    logic [19:0]    a_exp_s1, b_exp_s1, c_exp_s1;
    logic [3:0]     a_sign_s1, b_sign_s1, c_sign_s1;
    logic [3:0]     a_zero_s1, b_zero_s1;
    
    logic [17:0]    pp_0_s0_s1  [0:3];
    logic [24:0]    pp_1_s0_s1  [0:3];

    logic [27:0]    postalign_exp_s1;
    logic [27:0]    shift_amount_a_s1;
    logic [27:0]    shift_amount_prod_s1;
    logic [3:0]     lshift_stop_a_s1;
    logic [3:0]     rshift_stop_a_s1;
    logic [3:0]     rshift_stop_prod_s1;

    `UNUSED_VAR(fp_s1)
    `UNUSED_VAR(a_exp_s1)
    `UNUSED_VAR(b_exp_s1)
    `UNUSED_VAR(c_exp_s1)
    
    logic ready_s0;

    // In multiple fp32 mode, the `fp32_high` signal toggles when a transfer fires to the next stage.
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            fp32_high <= 1'b0;
        end else if (pipeline_valid[0] && ready_s0 && (mode == MULTIPLE_FP32)) begin
            fp32_high <= ~fp32_high;
        end
    end

    extractor u_extractor (
        .a                  (a),
        .b                  (b),
        .c                  (c),
        .mode               (mode),
        
        .c_dtype            (c_dtype),
        .ab_dtype           (ab_dtype),
        .a_nan              (a_nan), 
        .b_nan              (b_nan), 
        .c_nan              (c_nan),
        .a_inf              (a_inf), 
        .b_inf              (b_inf), 
        .c_inf              (c_inf),
        .a_zero             (a_zero),
        .b_zero             (b_zero),
        .mix                (mix),
        .fp                 (fp),
        .a_mant             (a_mant), 
        .b_mant             (b_mant), 
        .c_mant             (c_mant),
        .a_exp              (a_exp), 
        .b_exp              (b_exp), 
        .c_exp              (c_exp),
        .a_sign             (a_sign), 
        .b_sign             (b_sign), 
        .c_sign             (c_sign)
    );

    booth_mul u_booth_mul (
        .a                  (a_mant),
        .b                  (b_mant),
        .ab_dtype           (ab_dtype),
        .fp32_high          (fp32_high),
        
        .pp_0_s0            (pp_0_s0), 
        .pp_1_s0            (pp_1_s0)
    );

    aligner u_aligner (
        .mode               (mode),
        .mix                (mix),
        .c_dtype            (c_dtype),
        .ab_dtype           (ab_dtype),
        .exp_a              (a_exp), 
        .exp_b              (b_exp), 
        .exp_c              (c_exp),
        
        .postalign_exp      (postalign_exp), 
        .shift_amount_a     (shift_amount_a), 
        .shift_amount_prod  (shift_amount_prod), 
        .lshift_stop_a      (lshift_stop_a), 
        .rshift_stop_a      (rshift_stop_a), 
        .rshift_stop_prod   (rshift_stop_prod)
    );

    // stall pipeline
    assign pipeline_ready[0] = (mode == MULTIPLE_FP32)? ready_s0 && fp32_high : ready_s0;

    localparam DATAW_STAGE1 = 
        4 + 2 + 1 + // mode, round_mode, fp32_high
        3 + 3 + 4*3 + 4*3 + 1 + 1 + 32 + 20*3 + 4*3 + 4*2 + // c_dtype, ab_dtype, a_nan, b_nan, c_nan, a_inf, b_inf, c_inf, mix, fp, c_mant, a_exp, b_exp, c_exp, a_sign, b_sign, c_sign, a_zero, b_zero
        18*4 + 25*4 + // pp_0_s0, pp_1_s0
        28 + 28 + 28 + 4 + 4 + 4; // postalign_exp, shift_amount_a, shift_amount_prod, lshift_stop_a, rshift_stop_a, rshift_stop_prod

    pipe_register #(
        .DATAW              (DATAW_STAGE1)
    ) pipe_reg_stage1 (
        .clk                (clk),
        .rst_n              (rst_n),
        .valid_in           (pipeline_valid[0]),
        .ready_in           (ready_s0),
        .valid_out          (pipeline_valid[1]),
        .ready_out          (pipeline_ready[1]),
        .data_in            ({
            mode, round_mode, fp32_high,
            c_dtype, ab_dtype, a_nan, b_nan, c_nan, a_inf, b_inf, c_inf, mix, fp, c_mant, a_exp, b_exp, c_exp, a_sign, b_sign, c_sign, a_zero, b_zero,
            pp_0_s0[0], pp_0_s0[1], pp_0_s0[2], pp_0_s0[3], pp_1_s0[0], pp_1_s0[1], pp_1_s0[2], pp_1_s0[3],
            postalign_exp, shift_amount_a, shift_amount_prod, lshift_stop_a, rshift_stop_a, rshift_stop_prod
        }),
        .data_out           ({
            mode_s1, round_mode_s1, fp32_high_s1,
            c_dtype_s1, ab_dtype_s1, a_nan_s1, b_nan_s1, c_nan_s1, a_inf_s1, b_inf_s1, c_inf_s1, mix_s1, fp_s1,
            c_mant_s1, a_exp_s1, b_exp_s1, c_exp_s1, a_sign_s1, b_sign_s1, c_sign_s1, a_zero_s1, b_zero_s1, 
            pp_0_s0_s1[0], pp_0_s0_s1[1], pp_0_s0_s1[2], pp_0_s0_s1[3], pp_1_s0_s1[0], pp_1_s0_s1[1], pp_1_s0_s1[2], pp_1_s0_s1[3],
            postalign_exp_s1, shift_amount_a_s1, shift_amount_prod_s1, lshift_stop_a_s1, rshift_stop_a_s1, rshift_stop_prod_s1
        })
    );

    /******************************* Stage 2 *******************************/
    // Note for multiple fp32 mode:
    // In multiple fp32 mode, each input data is either high bit or low bit, marked by `fp32_high_s1`, in an iterleaving way.
    // For low bit, no output is generated, and the result (`pp_final_s1`) is latched in `pp_final_s1_r`.
    // For high bit, `pp_final_s1_r` is used to obtain the final output, and `pp_final_s1_r` is reset to 0.

    logic [48:0]    pp_final_s1 [0:1];
    logic [36:0]    pp_final_s1_r [0:1];
    logic           sticky_prod_alig_s1;
    logic [73:0]    postalign_mant_addend_s1;
    logic [3:0]     sticky_add_alig_s1;

    logic [1:0]     round_mode_s2;
    logic [2:0]     c_dtype_s2;
    logic [2:0]     ab_dtype_s2;
    logic [3:0]     a_nan_s2, b_nan_s2, c_nan_s2;
    logic [3:0]     a_inf_s2, b_inf_s2, c_inf_s2;
    logic [3:0]     a_zero_s2, b_zero_s2;
    logic           mix_s2;
    logic [3:0]     a_sign_s2, b_sign_s2, c_sign_s2;
    logic [48:0]    pp_final_s2 [0:1];
    logic           sticky_prod_alig_s2;
    logic [73:0]    postalign_mant_addend_s2;
    logic [3:0]     sticky_add_alig_s2;
    logic [27:0]    postalign_exp_s2;
    logic [3:0]     lshift_stop_a_s2;

    logic           valid_s1, ready_s1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pp_final_s1_r <= '{37'd0, 37'd0};
        end else if (pipeline_ready[1] && pipeline_valid[1] && (c_dtype_s1 == FP32) && !mix_s1) begin
            pp_final_s1_r <= fp32_high_s1? '{37'd0, 37'd0} : '{pp_final_s1[0][12+:37], pp_final_s1[1][12+:37]};
        end
    end

    adder_tree u_adder_tree (
        .mix                (mix_s1),
        .c_dtype            (c_dtype_s1),
        .ab_dtype           (ab_dtype_s1),
        .a_sign             (a_sign_s1),
        .b_sign             (b_sign_s1),

        .shift_amount_prod  (shift_amount_prod_s1),
        .rshift_stop_prod   (rshift_stop_prod_s1),

        .pp_0_s0            (pp_0_s0_s1), 
        .pp_1_s0            (pp_1_s0_s1), 
        .pp_fp32_low        (pp_final_s1_r),    // low 36bit partial product for fp32 multiplication, from the last output of `pp_final`
        
        .pp_final           (pp_final_s1),
        .sticky_sft_out     (sticky_prod_alig_s1)
    );

    addend_aligner u_addend_aligner (
        .mode               (mode_s1),
        .mix                (mix_s1),
        .c_dtype            (c_dtype_s1),
        .ab_dtype           (ab_dtype_s1),
        .mant_a             (c_mant_s1),
        .shift_amount_a     (shift_amount_a_s1),
        .lshift_stop_a      (lshift_stop_a_s1),
        .rshift_stop_a      (rshift_stop_a_s1),

        .postalign_mant_a   (postalign_mant_addend_s1),
        .sticky_shift_out   (sticky_add_alig_s1)
    );

    // filter pipeline
    assign pipeline_ready[1] = (mode_s1 == MULTIPLE_FP32)? ready_s1 || !fp32_high_s1 : ready_s1;               // Since low bit generates no output, `pipeline_ready[1]` can be asserted even when the next stage is not ready
    assign valid_s1 = (mode_s1 == MULTIPLE_FP32)? pipeline_valid[1] && fp32_high_s1 : pipeline_valid[1];       // Only high bit generates output.

    localparam DATAW_STAGE2 = 
        2 + 3 + 3 + 4*3 + 4*3 + 1 + 4*3 + 4*2 + // round_mode_s1, c_dtype_s1, ab_dtype_s1, a_nan_s1, b_nan_s1, c_nan_s1, a_inf_s1, b_inf_s1, c_inf_s1, mix_s1, a_sign_s1, b_sign_s1, c_sign_s1, a_zero_s1, b_zero_s1, 
        49*2 + // pp_final_s1
        74 + 28 + 4 + 1 + 4; // postalign_mant_addend_s1, postalign_exp_s1, lshift_stop_a_s1, sticky_prod_alig_s1, sticky_add_alig_s1
    
    pipe_register #(
        .DATAW              (DATAW_STAGE2)
    ) pipe_reg_stage2 (
        .clk                (clk),
        .rst_n              (rst_n),
        .valid_in           (valid_s1),
        .ready_in           (ready_s1),
        .valid_out          (pipeline_valid[2]),
        .ready_out          (pipeline_ready[2]),
        .data_in            ({
            round_mode_s1, c_dtype_s1, ab_dtype_s1, a_nan_s1, b_nan_s1, c_nan_s1, a_inf_s1, b_inf_s1, c_inf_s1, mix_s1, a_sign_s1, b_sign_s1, c_sign_s1, a_zero_s1, b_zero_s1,
            pp_final_s1[0], pp_final_s1[1],
            postalign_mant_addend_s1, postalign_exp_s1, lshift_stop_a_s1, sticky_prod_alig_s1, sticky_add_alig_s1
        }),
        .data_out           ({
            round_mode_s2, c_dtype_s2, ab_dtype_s2, a_nan_s2, b_nan_s2, c_nan_s2, a_inf_s2, b_inf_s2, c_inf_s2, mix_s2, a_sign_s2, b_sign_s2, c_sign_s2, a_zero_s2, b_zero_s2,
            pp_final_s2[0], pp_final_s2[1], 
            postalign_mant_addend_s2, postalign_exp_s2, lshift_stop_a_s2, sticky_prod_alig_s2, sticky_add_alig_s2
        })
    );

    /******************************* Stage 3 *******************************/

    logic [74:0]    addend_sum [0:1];
    logic           int_overflow_p;
    logic           int_overflow_n;
    
    logic [73:0]    result_unnorm_s2;
    logic [3:0]     result_sign_s2;
    logic [19:0]    loc_s2;
    logic [3:0]     no_one_s2;

    logic [73:0]    result_unnorm_s3;
    logic [3:0]     result_sign_s3;
    logic [19:0]    loc_s3;
    logic [3:0]     no_one_s3;
    logic           int_overflow_p_s3;
    logic           int_overflow_n_s3;

    logic [1:0]     round_mode_s3;
    logic [2:0]     c_dtype_s3;
    logic [2:0]     ab_dtype_s3;
    logic [3:0]     a_nan_s3, b_nan_s3, c_nan_s3;
    logic [3:0]     a_inf_s3, b_inf_s3, c_inf_s3;
    logic           mix_s3;
    logic [3:0]     a_sign_s3, b_sign_s3, c_sign_s3;
    logic [3:0]     a_zero_s3, b_zero_s3;
    logic           sticky_prod_alig_s3;
    logic [3:0]     sticky_add_alig_s3;
    logic [27:0]    postalign_exp_s3;
    logic [3:0]     lshift_stop_a_s3;

    `UNUSED_VAR(ab_dtype_s3)
    `UNUSED_VAR(lshift_stop_a_s3)

    addend_adder u_addend_adder (
        .postalign_mant_addend  (postalign_mant_addend_s2),
        .pp                     (pp_final_s2),
        .mix                    (mix_s2),
        .a_sign                 (a_sign_s2),
        .b_sign                 (b_sign_s2),
        .c_sign                 (c_sign_s2),
        .ab_dtype               (ab_dtype_s2),
        .c_dtype                (c_dtype_s2),
        
        .addend_sum             (addend_sum)
    );

    final_adder u_final_adder (
        .mix                    (mix_s2),    
        .c_dtype                (c_dtype_s2),    
        .ab_dtype               (ab_dtype_s2),        
        .addend_sum             (addend_sum),

        .result                 (result_unnorm_s2),
        .result_sign            (result_sign_s2),
        .int_overflow_p         (int_overflow_p),
        .int_overflow_n         (int_overflow_n)
    );

    lza u_lza(
        .addend_sum             (addend_sum),
        .c_dtype                (c_dtype_s2),
        .ab_dtype               (ab_dtype_s2),
        .mix                    (mix_s2),

        .loc                    (loc_s2),
        .no_one                 (no_one_s2)
    );

    localparam DATAW_STAGE3 = 
        2 + 3 + 3 + 4*3 + 4*3 + 1 + 4*3 + 4*2 + // round_mode_s2, c_dtype_s2, ab_dtype_s2, a_nan_s2, b_nan_s2, c_nan_s2, a_inf_s2, b_inf_s2, c_inf_s2, mix_s2, a_sign_s2, b_sign_s2, c_sign_s2 a_zero_s2, b_zero_s2
        28 + 4 + 1 + 4 + 2 + // postalign_exp_s2, lshift_stop_a_s2, sticky_prod_alig_s2, sticky_add_alig_s2, int_overflow_p, int_overflow_n,
        74 + 4 + 20 + 4; // result_unnorm_s2, result_sign_s2, loc_s2, no_one_s2

    pipe_register #(
        .DATAW              (DATAW_STAGE3)
    ) pipe_reg_stage3 (
        .clk                (clk),
        .rst_n              (rst_n),
        .valid_in           (pipeline_valid[2]),
        .ready_in           (pipeline_ready[2]),
        .valid_out          (pipeline_valid[3]),
        .ready_out          (pipeline_ready[3]),
        .data_in            ({
            round_mode_s2, c_dtype_s2, ab_dtype_s2, a_nan_s2, b_nan_s2, c_nan_s2, a_inf_s2, b_inf_s2, c_inf_s2, mix_s2, a_sign_s2, b_sign_s2, c_sign_s2, a_zero_s2, b_zero_s2,
            postalign_exp_s2, lshift_stop_a_s2, sticky_prod_alig_s2, sticky_add_alig_s2, int_overflow_p, int_overflow_n,
            result_unnorm_s2, result_sign_s2, loc_s2, no_one_s2
        }),
        .data_out           ({
            round_mode_s3, c_dtype_s3, ab_dtype_s3, a_nan_s3, b_nan_s3, c_nan_s3, a_inf_s3, b_inf_s3, c_inf_s3, mix_s3, a_sign_s3, b_sign_s3, c_sign_s3, a_zero_s3, b_zero_s3,
            postalign_exp_s3, lshift_stop_a_s3, sticky_prod_alig_s3, sticky_add_alig_s3, int_overflow_p_s3, int_overflow_n_s3,
            result_unnorm_s3, result_sign_s3, loc_s3, no_one_s3
        })
    );

    /******************************* Stage 4 *******************************/

    logic [31:0]    result_s3;
    logic [3:0]     overflow_s3;
    logic [3:0]     underflow_s3;
    logic [3:0]     inexact_s3;
    logic [3:0]     invalid_s3;
    
    normalizer u_normalizer (
        .mix                    (mix_s3),
        .c_dtype                (c_dtype_s3),
        .ab_dtype               (ab_dtype_s3),
        .round_mode             (round_mode_s3),
        .result_in              (result_unnorm_s3),
        .result_sign            (result_sign_s3),
        .lza                    (loc_s3),
        .no_one                 (no_one_s3),
        .a_nan                  (a_nan_s3),
        .b_nan                  (b_nan_s3),
        .c_nan                  (c_nan_s3),
        .a_inf                  (a_inf_s3),
        .b_inf                  (b_inf_s3),
        .c_inf                  (c_inf_s3),
        .a_sign                 (a_sign_s3),
        .b_sign                 (b_sign_s3),
        .c_sign                 (c_sign_s3),
        .a_zero                 (a_zero_s3),
        .b_zero                 (b_zero_s3),
        .postalign_exp          (postalign_exp_s3),
        .sticky_sft_out_addend  (sticky_add_alig_s3),
        .sticky_sft_out_prod    (sticky_prod_alig_s3),
        .int_overflow_p         (int_overflow_p_s3),
        .int_overflow_n         (int_overflow_n_s3),
        
        .result                 (result_s3),
        .overflow               (overflow_s3),
        .underflow              (underflow_s3),
        .inexact                (inexact_s3),
        .invalid                (invalid_s3)
    );

    localparam DATAW_STAGE4 = 32 + 4 + 4 + 4 + 4; // result, overflow, underflow, inexact, invalid

    pipe_register #(
        .DATAW              (DATAW_STAGE4)
    ) pipe_reg_stage4 (
        .clk                (clk),
        .rst_n              (rst_n),
        .valid_in           (pipeline_valid[3]),
        .ready_in           (pipeline_ready[3]),
        .valid_out          (pipeline_valid[4]),
        .ready_out          (pipeline_ready[4]),
        .data_in            ({result_s3, overflow_s3, underflow_s3, inexact_s3, invalid_s3}),
        .data_out           ({result, overflow, underflow, inexact, invalid})
    );

endmodule
