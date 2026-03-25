// Perform floating-point arithmetic: A * B + C
// Support different modes and rounding modes
import fma_pkg::*;
module fma_top (
    input logic clk,
    input logic rst_n,

    input logic [3:0] mode,
    input logic       round_mode,

    input  logic valid_in,
    output logic ready_in,

    input logic [31:0] a,
    input logic [31:0] b,
    input logic [31:0] c,

    output logic valid_out,
    input  logic ready_out,

    output logic [31:0] result
);

    logic [4:0] pipeline_valid;
    logic [4:0] pipeline_ready;

    assign pipeline_valid[0] = valid_in;
    assign ready_in = pipeline_ready[0];
    assign valid_out = pipeline_valid[4];
    assign pipeline_ready[4] = ready_out;

    /******************************* Stage 0 *******************************/
    // extractor, mul, aligner

    // extractor
    logic [ 3:0] mode_s0;
    logic [ 2:0] c_dtype_s0;
    logic [ 2:0] ab_dtype_s0;
    logic        mix_s0;
    logic [ 3:0] a_nan_s0;
    logic [ 3:0] b_nan_s0;
    logic [ 3:0] c_nan_s0;
    logic [ 3:0] a_inf_s0;
    logic [ 3:0] b_inf_s0;
    logic [ 3:0] c_inf_s0;
    logic [ 3:0] a_zero_s0;
    logic [ 3:0] b_zero_s0;
    logic [31:0] a_mant_s0;
    logic [31:0] b_mant_s0;
    logic [31:0] c_mant_s0;
    logic [19:0] a_exp_s0;
    logic [19:0] b_exp_s0;
    logic [19:0] c_exp_s0;
    logic [ 3:0] a_sign_s0;
    logic [ 3:0] b_sign_s0;
    logic [ 3:0] c_sign_s0;

    extractor u_extractor (
        .a       (a),
        .b       (b),
        .c       (c),
        .mode    (mode_s0),
        .c_dtype (c_dtype_s0),
        .ab_dtype(ab_dtype_s0),
        .mix     (mix_s0),
        .a_nan   (a_nan_s0),
        .b_nan   (b_nan_s0),
        .c_nan   (c_nan_s0),
        .a_inf   (a_inf_s0),
        .b_inf   (b_inf_s0),
        .c_inf   (c_inf_s0),
        .a_zero  (a_zero_s0),
        .b_zero  (b_zero_s0),
        .a_mant  (a_mant_s0),
        .b_mant  (b_mant_s0),
        .c_mant  (c_mant_s0),
        .a_exp   (a_exp_s0),
        .b_exp   (b_exp_s0),
        .c_exp   (c_exp_s0),
        .a_sign  (a_sign_s0),
        .b_sign  (b_sign_s0),
        .c_sign  (c_sign_s0)
    );

    // mul
    logic [17:0] mul_99_result_o_s0    [1:0];
    logic [ 9:0] mul_55_result_o_s0    [1:0];
    logic [13:0] mul_95_result_o_s0    [3:0];
    logic [35:0] mul_24_12_result_o_s0;

    mul u_mul (
        .a_mant            (a_mant_s0),
        .b_mant            (b_mant_s0),
        .ab_dtype          (ab_dtype_s0),
        .mul_99_result_o   (mul_99_result_o_s0),
        .mul_55_result_o   (mul_55_result_o_s0),
        .mul_95_result_o   (mul_95_result_o_s0),
        .mul_24_12_result_o(mul_24_12_result_o_s0)
    );

    // aligner
    logic [19:0] postalign_exp_s0;
    logic [11:0] shift_amount_a_s0;
    logic [19:0] shift_amount_prod_s0;
    logic [ 1:0] lshift_stop_a_s0;
    logic [ 1:0] rshift_stop_a_s0;
    logic [ 3:0] rshift_stop_prod_s0;

    aligner u_aligner (
        .mode             (mode_s0),
        .mix              (mix_s0),
        .c_dtype          (c_dtype_s0),
        .ab_dtype         (ab_dtype_s0),
        .exp_a            (exp_a_s0),
        .exp_b            (exp_b_s0),
        .exp_c            (exp_c_s0),
        .postalign_exp    (postalign_exp_s0),
        .shift_amount_a   (shift_amount_a_s0),
        .shift_amount_prod(shift_amount_prod_s0),
        .lshift_stop_a    (lshift_stop_a_s0),
        .rshift_stop_a    (rshift_stop_a_s0),
        .rshift_stop_prod (rshift_stop_prod_s0)
    );



    /******************************* Stage 1 *******************************/
    // adder_tree, addend_aligner

    logic [3:0]
        a_nan_s1,
        b_nan_s1,
        c_nan_s1,
        a_inf_s1,
        b_inf_s1,
        c_inf_s1,
        a_zero_s1,
        b_zero_s1,
        a_mant_s1,
        b_mant_s1,
        c_mant_s1,
        a_exp_s1,
        b_exp_s1,
        c_exp_s1,
        a_sign_s1,
        b_sign_s1,
        c_sign_s1;
    logic [           19:0] postalign_exp_s1;
    logic [           11:0] shift_amount_a_s1;
    logic [            1:0] lshift_stop_a_s1;
    logic [            3:0] rshift_stop_a_s1;

    // adder_tree
    logic                   mix_s1;
    logic [            2:0] c_dtype_s1;
    logic [            2:0] ab_dtype_s1;
    logic [            3:0] mode_s1;
    logic [           19:0] shift_amount_prod_s1;
    logic [            3:0] rshift_stop_prod_s1;
    logic [            3:0] sticky_prod_s1;
    logic [           17:0] mul_99_result_i_s1    [1:0];
    logic [            9:0] mul_55_result_i_s1    [1:0];
    logic [           13:0] mul_95_result_i_s1    [3:0];
    logic [           35:0] mul_24_12_result_i_s1;
    logic [2*MANT_FP32+4:0] pp_s1                 [0:1];

    adder_tree u_adder_tree (
        .mix               (mix_s1),
        .c_dtype           (c_dtype_s1),
        .ab_dtype          (ab_dtype_s1),
        .mode              (mode_s1),
        .a_sign            (a_sign_s1),
        .b_sign            (b_sign_s1),
        .shift_amount_prod (shift_amount_prod_s1),
        .rshift_stop_prod  (rshift_stop_prod_s1),
        .sticky_prod       (sticky_prod_s1),
        .mul_99_result_i   (mul_99_result_i_s1),
        .mul_55_result_i   (mul_55_result_i_s1),
        .mul_95_result_i   (mul_95_result_i_s1),
        .mul_24_12_result_i(mul_24_12_result_i_s1),
        .pp                (pp_s1)
    );

    // addend_aligner
    logic [31:0] mant_addend_s1;
    logic [27:0] sft_amt_addend_s1;
    logic [ 1:0] lsft_stop_addend_s1;
    logic [ 1:0] rsft_stop_addend_s1;
    logic [74:0] postalign_mant_addend_s1;
    logic [ 1:0] sticky_addend_s1;

    assign sft_amt_addend_s1   = shift_amount_a_s1;
    assign lsft_stop_addend_s1 = lshift_stop_a_s1;
    assign rsft_stop_addend_s1 = rshift_stop_a_s1;

    addend_aligner u_addend_aligner (
        .mode                 (mode_s1),
        .ab_dtype             (ab_dtype_s1),
        .mant_addend          (mant_addend_s1),
        .sft_amt_addend       (sft_amt_addend_s1),
        .lsft_stop_addend     (lsft_stop_addend_s1),
        .rsft_stop_addend     (rsft_stop_addend_s1),
        .postalign_mant_addend(postalign_mant_addend_s1),
        .sticky_addend        (sticky_addend_s1)
    );

    /******************************* Stage 2 *******************************/
    // addend_adder, final_adder, lzc

    logic                   mix_s2;
    logic [            2:0] c_dtype_s2;
    logic [            2:0] ab_dtype_s2;
    logic [            3:0] sticky_prod_s2;

    // addend_adder
    logic [3*MANT_FP32+5:0] postalign_mant_addend_s2;
    logic [2*MANT_FP32+4:0] pp_s2                    [0:1];
    logic [            3:0] a_sign_s2;
    logic [            3:0] b_sign_s2;
    logic [            3:0] c_sign_s2;
    logic [            3:0] mode_s2;
    logic [            1:0] sticky_addend_s2;
    logic [3*MANT_FP32+6:0] addend_sum_s2            [0:1];

    addend_adder u_addend_adder (
        .postalign_mant_addend(postalign_mant_addend_s2),
        .pp                   (pp_s2),
        .a_sign               (a_sign_s2),
        .b_sign               (b_sign_s2),
        .c_sign               (c_sign_s2),
        .mode                 (mode_s2),
        .sticky_addend        (sticky_addend_s2),
        .addend_sum           (addend_sum_s2)
    );

    // final_adder
    logic [3*MANT_FP32+5:0] result_mant_s2;
    logic [            1:0] result_sign_s2;

    final_adder u_final_adder (
        .mode       (mode_s2),
        .a_sign     (a_sign_s2),
        .b_sign     (b_sign_s2),
        .c_sign     (c_sign_s2),
        .addend_sum (addend_sum_s2),
        .result_mant(result_mant_s2),
        .result_sign(result_sign_s2)
    );

    // lzc
    logic [11:0] lzc_s2;
    logic [ 1:0] no_one_s2;
    lzc u_lzc (
        .result(result_mant_s2),
        .mode  (mode_s2),
        .lzc   (lzc_s2),
        .no_one(no_one_s2)
    );

    /******************************* Stage 3 *******************************/
    // normalizer
    logic [3*MANT_FP32+5:0] result_mant_s3;
    logic [            1:0] result_sign_s3;
    logic [           11:0] lzc_s3;
    logic [            1:0] no_one_s3;
    logic [            3:0] mode_s3;
    logic [3:0]
        a_nan_s3,
        b_nan_s3,
        c_nan_s3,
        a_inf_s3,
        b_inf_s3,
        c_inf_s3,
        a_sign_s3,
        b_sign_s3,
        c_sign_s3,
        a_zero_s3,
        b_zero_s3;
    logic        round_mode_s3;
    logic [19:0] postalign_exp_s3;
    logic [ 1:0] sticky_addend_s3;
    logic [ 3:0] sticky_prod_s3;
    logic [31:0] result_s3;

    fma_normalizer u_fma_normalizer (
        .result_mant  (result_mant_s3),
        .result_sign  (result_sign_s3),
        .lzc          (lzc_s3),
        .no_one       (no_one_s3),
        .mode         (mode_s3),
        .a_nan        (a_nan_s3),
        .b_nan        (b_nan_s3),
        .c_nan        (c_nan_s3),
        .a_inf        (a_inf_s3),
        .b_inf        (b_inf_s3),
        .c_inf        (c_inf_s3),
        .a_sign       (a_sign_s3),
        .b_sign       (b_sign_s3),
        .c_sign       (c_sign_s3),
        .a_zero       (a_zero_s3),
        .b_zero       (b_zero_s3),
        .round_mode   (round_mode_s3),
        .postalign_exp(postalign_exp_s3),
        .sticky_addend(sticky_addend_s3),
        .sticky_prod  (sticky_prod_s3),
        .result       (result_s3)
    );


    // stage 0 pipeline register
    localparam DATAW_STAGE0 = $bits(
        {
            // extractor
            mode_s0,
            c_dtype_s0,
            ab_dtype_s0,
            mix_s0,
            a_nan_s0,
            b_nan_s0,
            c_nan_s0,
            a_inf_s0,
            b_inf_s0,
            c_inf_s0,
            a_zero_s0,
            b_zero_s0,
            a_mant_s0,
            b_mant_s0,
            c_mant_s0,
            a_exp_s0,
            b_exp_s0,
            c_exp_s0,
            a_sign_s0,
            b_sign_s0,
            c_sign_s0,

            // mul
            ab_dtype_s0,
            mul_99_result_o_s0[0],
            mul_99_result_o_s0[1],
            mul_55_result_o_s0[0],
            mul_55_result_o_s0[1],
            mul_95_result_o_s0[0],
            mul_95_result_o_s0[1],
            mul_95_result_o_s0[2],
            mul_95_result_o_s0[3],
            mul_24_12_result_o_s0,

            // aligner
            postalign_exp_s0,
            shift_amount_a_s0,
            shift_amount_prod_s0,
            lshift_stop_a_s0,
            rshift_stop_a_s0,
            rshift_stop_prod_s0
        }
    );

    pipe_register #(
        .DATAW(DATAW_STAGE1)
    ) pipe_reg_stage0 (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(pipeline_valid[0]),
        .ready_in(pipeline_ready[0]),
        .valid_out(pipeline_valid[1]),
        .ready_out(pipeline_ready[1]),
        .data_in({
            // extractor
            mode_s0,
            c_dtype_s0,
            ab_dtype_s0,
            mix_s0,
            a_nan_s0,
            b_nan_s0,
            c_nan_s0,
            a_inf_s0,
            b_inf_s0,
            c_inf_s0,
            a_zero_s0,
            b_zero_s0,
            a_mant_s0,
            b_mant_s0,
            c_mant_s0,
            a_exp_s0,
            b_exp_s0,
            c_exp_s0,
            a_sign_s0,
            b_sign_s0,
            c_sign_s0,

            // mul
            ab_dtype_s0,

            // aligner
            postalign_exp_s0,
            shift_amount_a_s0,
            shift_amount_prod_s0,
            lshift_stop_a_s0,
            rshift_stop_a_s0,
            rshift_stop_prod_s0
        }),
        .data_out({
            // extractor
            mode_s1,
            c_dtype_s1,
            ab_dtype_s1,
            mix_s1,
            a_nan_s1,
            b_nan_s1,
            c_nan_s1,
            a_inf_s1,
            b_inf_s1,
            c_inf_s1,
            a_zero_s1,
            b_zero_s1,
            a_mant_s1,
            b_mant_s1,
            c_mant_s1,
            a_exp_s1,
            b_exp_s1,
            c_exp_s1,
            a_sign_s1,
            b_sign_s1,
            c_sign_s1,

            // mul
            ab_dtype_s1,

            // aligner
            postalign_exp_s1,
            shift_amount_a_s1,
            shift_amount_prod_s1,
            lshift_stop_a_s1,
            rshift_stop_a_s1,
            rshift_stop_prod_s1
        })
    );

    // stage 1 pipeline register
    localparam DATAW_STAGE1 = $bits(
        {
            // adder_tree
            mix_s1,
            c_dtype_s1,
            ab_dtype_s1,
            mode_s1,
            a_sign_s1,
            b_sign_s1,
            sticky_prod_s1,
            pp_s1[0],
            pp_s1[1],

            // addend_aligner
            postalign_mant_addend_s1,
            sticky_addend_s1
        }
    );

    pipe_register #(
        .DATAW(DATAW_STAGE1)
    ) pipe_reg_stage1 (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(pipeline_valid[1]),
        .ready_in(pipeline_ready[1]),
        .valid_out(pipeline_valid[2]),
        .ready_out(pipeline_ready[2]),
        .data_in({
            // adder_tree
            mix_s1,
            c_dtype_s1,
            ab_dtype_s1,
            mode_s1,
            a_sign_s1,
            b_sign_s1,
            sticky_prod_s1,
            pp_s1[0],
            pp_s1[1],

            // addend_aligner
            postalign_mant_addend_s1,
            sticky_addend_s1
        }),
        .data_out({
            // adder_tree
            mix_s2,
            c_dtype_s2,
            ab_dtype_s2,
            mode_s2,
            a_sign_s2,
            b_sign_s2,
            sticky_prod_s2,
            pp_s2[0],
            pp_s2[1],

            // addend_aligner
            postalign_mant_addend_s2,
            sticky_addend_s2
        })
    );

    // stage 2 pipeline register
    localparam DATAW_STAGE2 = $bits(
        {
            // addend_adder

            a_sign_s2,
            b_sign_s2,
            c_sign_s2,
            mode_s2,
            sticky_addend_s2,


            // final_adder
            result_mant_s2,
            result_sign_s2,

            // lzc
            lzc_s2,
            no_one_s2
        }
    );


    pipe_register #(
        .DATAW(DATAW_STAGE2)
    ) pipe_reg_stage2 (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(pipeline_valid[2]),
        .ready_in(pipeline_ready[2]),
        .valid_out(pipeline_valid[3]),
        .ready_out(pipeline_ready[3]),
        .data_in({
            // addend_adder

            a_sign_s2,
            b_sign_s2,
            c_sign_s2,
            mode_s2,
            sticky_addend_s2,


            // final_adder
            result_mant_s2,
            result_sign_s2,

            // lzc
            lzc_s2,
            no_one_s2
        }),
        .data_out({
            // addend_adder

            a_sign_s3,
            b_sign_s3,
            c_sign_s3,
            mode_s3,
            sticky_addend_s3,


            // final_adder
            result_mant_s3,
            result_sign_s3,

            // lzc
            lzc_s3,
            no_one_s3
        })
    );

    // stage 4 pipeline register
    localparam DATAW_STAGE3 = $bits({result_s3});

    pipe_register #(
        .DATAW(DATAW_STAGE3)
    ) pipe_reg_stage3 (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (pipeline_valid[3]),
        .ready_in (pipeline_ready[3]),
        .valid_out(pipeline_valid[4]),
        .ready_out(pipeline_ready[4]),
        .data_in  ({result_s3}),
        .data_out ({result})
    );

endmodule
