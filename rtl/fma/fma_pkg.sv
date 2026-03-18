package fma_pkg;
    
    parameter STANDARD_FP32_ENABLE = 1'b1; // enable standard fp32 mode
    parameter MIXED_FP32_ENABLE = 1'b1; // enable mixed fp8 fp32, mixed fp16 fp32, mixed bf16 fp32 mode

    // Modes
    parameter MIXED_INT4 = 4'd0;
    parameter MIXED_INT8 = 4'd1;
    parameter MIXED_FP8_FP16 = 4'd2;
    parameter MIXED_FP8_BF16 = 4'd3;
    parameter MIXED_FP8_FP32 = 4'd4;
    parameter MIXED_FP8_TF32 = 4'd5;
    parameter MIXED_FP16_FP32 = 4'd6;
    parameter MIXED_FP16_TF32 = 4'd7;
    parameter MIXED_BF16_FP32 = 4'd8;
    parameter MIXED_BF16_TF32 = 4'd9;
    parameter STANDARD_FP16 = 4'd10;
    parameter STANDARD_BF16 = 4'd11;
    parameter STANDARD_FP32 = 4'd12;
    parameter STANDARD_TF32 = 4'd13;

    // Dtypes
    parameter INT4 = 3'd0;
    parameter INT8 = 3'd1;
    parameter FP8 = 3'd2;
    parameter FP16 = 3'd3;
    parameter BF16 = 3'd4;
    parameter FP32 = 3'd5;
    parameter TF32 = 3'd6;
    parameter INT32 = 3'd7;

    // FP8 (e5m2fnuz)
    parameter EXP_FP8 = 5;
    parameter MANT_FP8 = 2;
    parameter BIAS_FP8 = 16;

    // FP16
    parameter EXP_FP16 = 5;
    parameter MANT_FP16 = 10;
    parameter BIAS_FP16 = 15;

    // BF16
    parameter EXP_BF16 = 8;
    parameter MANT_BF16 = 7;
    parameter BIAS_BF16 = 127;

    // FP32
    parameter EXP_FP32 = 8;
    parameter MANT_FP32 = 23;
    parameter BIAS_FP32 = 127;

    // TF32
    parameter EXP_TF32 = 8;
    parameter MANT_TF32 = 10;
    parameter BIAS_TF32 = 127;

    //round mode
    parameter RM_TRUNC = 0;
    parameter RM_ODD = 1;

endpackage
