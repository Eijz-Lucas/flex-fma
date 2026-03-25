import fma_pkg::*;
module fma_normalizer (
    input  logic [3*MANT_FP32+5:0] result_mant,
    input  logic [            1:0] result_sign,
    input  logic [           11:0] lzc,
    input  logic [            1:0] no_one,
    input  logic [            3:0] mode,
    input  logic [            3:0] a_nan,
    b_nan,
    c_nan,
    a_inf,
    b_inf,
    c_inf,
    a_sign,
    b_sign,
    c_sign,
    a_zero,
    b_zero,
    input  logic                   round_mode,
    input  logic [           19:0] postalign_exp,
    input  logic [            1:0] sticky_addend,
    input  logic [            3:0] sticky_prod,
    output logic [           31:0] result
);

    logic [3*MANT_FP16+6:0] mant_for_fp16_mixed;
    logic [3*MANT_FP16+4:0] mant_for_fp16;
    logic [           15:0] result_fp16         [1:0];
    logic [3*MANT_BF16+6:0] mant_for_bf16_mixed;
    logic [3*MANT_BF16+4:0] mant_for_bf16;
    logic [           15:0] result_bf16         [1:0];
    logic [3*MANT_FP32+5:0] mant_for_fp32;
    logic [           31:0] result_fp32;

    logic                   sticky_product;
    assign sticky_product = |sticky_prod;

    always_comb begin
        mant_for_fp16_mixed = 'd0;
        mant_for_fp16 = 'd0;
        mant_for_bf16_mixed = 'd0;
        mant_for_bf16 = 'd0;
        mant_for_fp32 = 'd0;
        unique case (mode)
            STANDARD_FP16: begin
                mant_for_fp16_mixed = {result_mant[0+:3*MANT_FP16+5], 2'd0};
                mant_for_fp16 = result_mant[3*MANT_FP16+5+:3*MANT_FP16+5];
            end
            STANDARD_BF16: begin
                mant_for_bf16_mixed = {result_mant[0+:3*MANT_BF16+5], 2'd0};
                mant_for_bf16 = result_mant[3*MANT_BF16+5+:3*MANT_BF16+5];
            end
            STANDARD_FP32: begin
                mant_for_fp32 = {result_mant[0+:3*MANT_FP32+5], 1'b0};
            end
            MIXED_FP8_FP16: begin
                mant_for_fp16_mixed = result_mant[0+:3*MANT_FP16+7];
            end
            MIXED_FP8_BF16: begin
                mant_for_bf16_mixed = result_mant[0+:3*MANT_BF16+7];
            end
            MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                mant_for_fp32 = result_mant;
            end
            default: begin
                mant_for_bf16_mixed = 'd0;
                mant_for_bf16 = 'd0;
                mant_for_bf16_mixed = 'd0;
                mant_for_bf16 = 'd0;
                mant_for_fp32 = 'd0;
            end
        endcase
    end

    always_comb begin
        result = 'd0;
        unique case (mode)
            MIXED_INT4, MIXED_INT8: begin
                result = result_mant[31:0];
            end
            STANDARD_FP16: begin
                result = {result_fp16[1], result_fp16[0]};
            end
            STANDARD_BF16: begin
                result = {result_bf16[1], result_bf16[0]};
            end
            STANDARD_FP32, MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                result = result_fp32;
            end
            MIXED_FP8_FP16: begin
                result = result_fp16[0];
            end
            MIXED_FP8_BF16: begin
                result = result_bf16[0];
            end
            default: begin
                result = 'dx;
            end
        endcase
    end

    // fp16 normalizer
    normalizer #(
        .DATA_LEN  (3 * MANT_FP16 + 7),
        .LZC_WIDTH (6),
        .EXP_WIDTH (EXP_FP16),
        .MANT_WIDTH(MANT_FP16),
        .SUBNORMAL (1)
    ) u_normalizer_fp16_mixed (
        .data_in      (mant_for_fp16_mixed),
        .result_sign  (result_sign[0]),
        .lzc          (lzc[5:0]),
        .no_one       (no_one[0]),
        .a_nan        (a_nan[0]),
        .b_nan        (b_nan[0]),
        .c_nan        (c_nan[0]),
        .a_inf        (a_inf[0]),
        .b_inf        (b_inf[0]),
        .c_inf        (c_inf[0]),
        .a_sign       (a_sign[0]),
        .b_sign       (b_sign[0]),
        .c_sign       (c_sign[0]),
        .a_zero       (a_zero[0]),
        .b_zero       (b_zero[0]),
        .round_mode   (round_mode),
        .postalign_exp(postalign_exp[6:0]),
        .sticky_addend(sticky_addend[0]),
        .sticky_prod  (sticky_product),
        .result       (result_fp16[0])
    );

    normalizer #(
        .DATA_LEN  (3 * MANT_FP16 + 5),
        .LZC_WIDTH (6),
        .EXP_WIDTH (EXP_FP16),
        .MANT_WIDTH(MANT_FP16),
        .SUBNORMAL (1)
    ) u_normalizer_fp16 (
        .data_in      (mant_for_fp16),
        .result_sign  (result_sign[1]),
        .lzc          (lzc[11:6]),
        .no_one       (no_one[1]),
        .a_nan        (a_nan[1]),
        .b_nan        (b_nan[1]),
        .c_nan        (c_nan[1]),
        .a_inf        (a_inf[1]),
        .b_inf        (b_inf[1]),
        .c_inf        (c_inf[1]),
        .a_sign       (a_sign[1]),
        .b_sign       (b_sign[1]),
        .c_sign       (c_sign[1]),
        .a_zero       (a_zero[1]),
        .b_zero       (b_zero[1]),
        .round_mode   (round_mode),
        .postalign_exp(postalign_exp[13:7]),
        .sticky_addend(sticky_addend[1]),
        .sticky_prod  (sticky_product),
        .result       (result_fp16[1])
    );

    // bf16 normalizer
    normalizer #(
        .DATA_LEN  (3 * MANT_BF16 + 7),
        .LZC_WIDTH (6),
        .EXP_WIDTH (EXP_BF16),
        .MANT_WIDTH(MANT_BF16),
        .SUBNORMAL (0)
    ) u_normalizer_bf16_mixed (
        .data_in      (mant_for_bf16_mixed),
        .result_sign  (result_sign[0]),
        .lzc          (lzc[5:0]),
        .no_one       (no_one[0]),
        .a_nan        (a_nan[0]),
        .b_nan        (b_nan[0]),
        .c_nan        (c_nan[0]),
        .a_inf        (a_inf[0]),
        .b_inf        (b_inf[0]),
        .c_inf        (c_inf[0]),
        .a_sign       (a_sign[0]),
        .b_sign       (b_sign[0]),
        .c_sign       (c_sign[0]),
        .a_zero       (a_zero[0]),
        .b_zero       (b_zero[0]),
        .round_mode   (round_mode),
        .postalign_exp(postalign_exp[9:0]),
        .sticky_addend(sticky_addend[0]),
        .sticky_prod  (sticky_product),
        .result       (result_bf16[0])
    );

    // fp32 normalizer
    normalizer #(
        .DATA_LEN  (3 * MANT_BF16 + 5),
        .LZC_WIDTH (6),
        .EXP_WIDTH (EXP_BF16),
        .MANT_WIDTH(MANT_BF16),
        .SUBNORMAL (0)
    ) u_normalizer_bf16 (
        .data_in      (mant_for_bf16),
        .result_sign  (result_sign[1]),
        .lzc          (lzc[11:6]),
        .no_one       (no_one[1]),
        .a_nan        (a_nan[1]),
        .b_nan        (b_nan[1]),
        .c_nan        (c_nan[1]),
        .a_inf        (a_inf[1]),
        .b_inf        (b_inf[1]),
        .c_inf        (c_inf[1]),
        .a_sign       (a_sign[1]),
        .b_sign       (b_sign[1]),
        .c_sign       (c_sign[1]),
        .a_zero       (a_zero[1]),
        .b_zero       (b_zero[1]),
        .round_mode   (round_mode),
        .postalign_exp(postalign_exp[19:10]),
        .sticky_addend(sticky_addend[1]),
        .sticky_prod  (sticky_product),
        .result       (result_bf16[1])
    );

    normalizer #(
        .DATA_LEN  (3 * MANT_FP32 + 6),
        .LZC_WIDTH (7),
        .EXP_WIDTH (EXP_FP32),
        .MANT_WIDTH(MANT_FP32),
        .SUBNORMAL (1)
    ) u_normalizer_fp32 (
        .data_in      (mant_for_fp32),
        .result_sign  (result_sign[0]),
        .lzc          (lzc[6:0]),
        .no_one       (no_one[0]),
        .a_nan        (a_nan[0]),
        .b_nan        (b_nan[0]),
        .c_nan        (c_nan[0]),
        .a_inf        (a_inf[0]),
        .b_inf        (b_inf[0]),
        .c_inf        (c_inf[0]),
        .a_sign       (a_sign[0]),
        .b_sign       (b_sign[0]),
        .c_sign       (c_sign[0]),
        .a_zero       (a_zero[0]),
        .b_zero       (b_zero[0]),
        .round_mode   (round_mode),
        .postalign_exp(postalign_exp[9:0]),
        .sticky_addend(sticky_addend[0]),
        .sticky_prod  (sticky_product),
        .result       (result_fp32)
    );


endmodule
