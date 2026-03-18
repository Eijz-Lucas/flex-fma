import fma_pkg::*;
`include "fma_pkg"
module extractor (
    input logic [31:0] a,
    input logic [31:0] b,
    input logic [31:0] c,
    input logic [ 3:0] mode,

    output logic [2:0] c_dtype,
    output logic [2:0] ab_dtype,
    output logic       mix,
    output logic [3:0] a_nan,
    output logic [3:0] b_nan,
    output logic [3:0] c_nan,
    output logic [3:0] a_inf,
    output logic [3:0] b_inf,
    output logic [3:0] c_inf,
    output logic [3:0] a_zero,
    output logic [3:0] b_zero,

    output logic [31:0] a_mant,
    output logic [31:0] b_mant,
    output logic [31:0] c_mant,
    output logic [19:0] a_exp,
    output logic [19:0] b_exp,
    output logic [19:0] c_exp,
    output logic [ 3:0] a_sign,
    output logic [ 3:0] b_sign,
    output logic [ 3:0] c_sign
);

    logic [3:0] a_subnormal, b_subnormal, c_subnormal;

    always_comb begin
        mix = (mode <= 4'd9) ? 'b1 : 'b0;
        case (mode)
            MIXED_INT4, MIXED_INT8: begin
                c_dtype = INT32;
            end
            MIXED_FP8_FP16, STANDARD_FP16: begin
                c_dtype = FP16;
            end
            MIXED_FP8_BF16, STANDARD_BF16: begin
                c_dtype = BF16;
            end
            MIXED_FP8_FP32, MIXED_FP16_FP32, MIXED_BF16_FP32, STANDARD_FP32: begin
                c_dtype = FP32;
            end
            MIXED_FP8_TF32, MIXED_BF16_TF32, MIXED_FP16_TF32: begin
                c_dtype = TF32;
            end
            default: begin
                c_dtype = 'd0;
            end
        endcase
        case (mode)
            MIXED_INT4: begin
                ab_dtype = INT4;
            end
            MIXED_INT8: begin
                ab_dtype = INT8;
            end
            MIXED_FP8_FP16, MIXED_FP8_BF16, MIXED_FP8_FP32, MIXED_FP8_TF32: begin
                ab_dtype = FP8;
            end
            MIXED_FP16_FP32, MIXED_FP16_TF32, STANDARD_FP16: begin
                ab_dtype = FP16;
            end
            MIXED_BF16_FP32, MIXED_BF16_TF32, STANDARD_BF16: begin
                ab_dtype = BF16;
            end
            STANDARD_FP32: begin
                ab_dtype = FP32;
            end
            STANDARD_TF32: begin
                ab_dtype = TF32;
            end
            default: begin
                ab_dtype = 'd0;
            end
        endcase
    end

    // Subnormal, NaN, Inf, Zero detection
    always_comb begin
        a_nan = 4'b0000;
        b_nan = 4'b0000;
        c_nan = 4'b0000;
        a_inf = 4'b0000;
        b_inf = 4'b0000;
        c_inf = 4'b0000;
        a_subnormal = 4'b0000;
        b_subnormal = 4'b0000;
        c_subnormal = 4'b0000;
        a_zero = 4'b0000;
        b_zero = 4'b0000;
        case (c_dtype)
            FP32: begin
                c_nan       = (c[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'hFF && c[MANT_FP32-1:0] != 23'd0) ? 4'b0001 : 4'b0000;
                c_subnormal = (c[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'h00) ? 4'b0001 : 4'b0000;
                c_inf       = (c[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'hFF && c[MANT_FP32-1:0] == 23'd0) ? 4'b0001 : 4'b0000;
            end
            FP16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    c_nan[i]       = (c[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h1F && c[MANT_FP16-1+i*16-:MANT_FP16] != 10'd0) ? 1'b1 : 1'b0;
                    c_subnormal[i] = (c[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h00) ? 1'b1 : 1'b0;
                    c_inf[i]       = (c[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h1F && c[MANT_FP16-1+i*16-:MANT_FP16] == 10'd0) ? 1'b1 : 1'b0;
                end
            end
            BF16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    c_nan[i]       = (c[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'hFF && c[MANT_BF16-1+i*16-:MANT_BF16] != 7'd0) ? 1'b1 : 1'b0;
                    c_subnormal[i] = (c[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'h00) ? 1'b1 : 1'b0;
                    c_inf[i]       = (c[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'hFF && c[MANT_BF16-1+i*16-:MANT_BF16] == 7'd0) ? 1'b1 : 1'b0;
                end
            end
            FP8: begin
                for (int i = 0; i < 4; i = i + 1) begin
                    c_nan[i]       = (c[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8] == 5'h1F && c[MANT_FP8-1+i*8-:MANT_FP8] != 2'd0) ? 1'b1 : 1'b0;
                    c_nan[i] = (c[8*i+:8] == 8'b1000_0000) ? 1'b1 : 1'b0;
                    c_subnormal[i] = (c[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8] == 5'h00) ? 1'b1 : 1'b0;
                    c_inf[i] = 1'b0;
                end
            end
            default: begin
                c_nan = 4'b0000;
                c_inf = 4'b0000;
            end
        endcase
        case (ab_dtype)
            FP32: begin
                a_nan       = (a[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'hFF && a[MANT_FP32-1:0] != 23'd0) ? 4'b0001 : 4'b0000;
                b_nan       = (b[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'hFF && b[MANT_FP32-1:0] != 23'd0) ? 4'b0001 : 4'b0000;
                a_subnormal = (a[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'h00) ? 4'b0001 : 4'b0000;
                b_subnormal = (b[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'h00) ? 4'b0001 : 4'b0000;
                a_inf       = (a[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'hFF && a[MANT_FP32-1:0] == 23'd0) ? 4'b0001 : 4'b0000;
                b_inf       = (b[EXP_FP32+MANT_FP32-1-:EXP_FP32] == 8'hFF && b[MANT_FP32-1:0] == 23'd0) ? 4'b0001 : 4'b0000;
                a_zero = (a[EXP_FP32+MANT_FP32-1:0] == 'd0) ? 4'b0001 : 4'b0000;
                b_zero = (b[EXP_FP32+MANT_FP32-1:0] == 'd0) ? 4'b0001 : 4'b0000;
            end
            FP16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_nan[i]       = (a[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h1F && a[MANT_FP16-1+i*16-:MANT_FP16] != 10'd0) ? 1'b1 : 1'b0;
                    b_nan[i]       = (b[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h1F && b[MANT_FP16-1+i*16-:MANT_FP16] != 10'd0) ? 1'b1 : 1'b0;
                    a_subnormal[i] = (a[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h00) ? 1'b1 : 1'b0;
                    b_subnormal[i] = (b[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h00) ? 1'b1 : 1'b0;
                    a_inf[i]       = (a[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h1F && a[MANT_FP16-1+i*16-:MANT_FP16] == 10'd0) ? 1'b1 : 1'b0;
                    b_inf[i]       = (b[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16] == 5'h1F && b[MANT_FP16-1+i*16-:MANT_FP16] == 10'd0) ? 1'b1 : 1'b0;
                    a_zero[i] = (a[i*16+:EXP_FP16+MANT_FP16] == 'd0);
                    b_zero[i] = (b[i*16+:EXP_FP16+MANT_FP16] == 'd0);
                end
            end
            BF16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_nan[i]       = (a[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'hFF && a[MANT_BF16-1+i*16-:MANT_BF16] != 7'd0) ? 1'b1 : 1'b0;
                    b_nan[i]       = (b[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'hFF && b[MANT_BF16-1+i*16-:MANT_BF16] != 7'd0) ? 1'b1 : 1'b0;
                    a_subnormal[i] = (a[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'h00) ? 1'b1 : 1'b0;
                    b_subnormal[i] = (b[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'h00) ? 1'b1 : 1'b0;
                    a_inf[i]       = (a[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'hFF && a[MANT_BF16-1+i*16-:MANT_BF16] == 7'd0) ? 1'b1 : 1'b0;
                    b_inf[i]       = (b[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16] == 8'hFF && b[MANT_BF16-1+i*16-:MANT_BF16] == 7'd0) ? 1'b1 : 1'b0;
                    a_zero[i] = (a[i*16+:EXP_BF16+MANT_BF16] == 'd0);
                    b_zero[i] = (b[i*16+:EXP_BF16+MANT_BF16] == 'd0);
                end
            end
            FP8: begin
                for (int i = 0; i < 4; i = i + 1) begin
                    a_nan[i] = (a[8*i+:8] == 8'b1000_0000) ? 1'b1 : 1'b0;
                    b_nan[i] = (b[8*i+:8] == 8'b1000_0000) ? 1'b1 : 1'b0;
                    a_subnormal[i] = (a[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8] == 5'h00) ? 1'b1 : 1'b0;
                    b_subnormal[i] = (b[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8] == 5'h00) ? 1'b1 : 1'b0;
                    a_inf[i]       = 1'b0;
                    b_inf[i]       = 1'b0;
                    a_zero[i] = (a[i*8+:EXP_FP8+MANT_FP8] == 'd0);
                    b_zero[i] = (b[i*8+:EXP_FP8+MANT_FP8] == 'd0);
                end
            end
            default: begin
                a_nan = 4'b0000;
                b_nan = 4'b0000;
                a_inf = 4'b0000;
                b_inf = 4'b0000;
            end
        endcase
    end

    always_comb begin
        a_mant = 'd0;
        b_mant = 'd0;
        c_mant = 'd0;
        a_exp  = 'd0;
        b_exp  = 'd0;
        c_exp  = 'd0;
        a_sign = 'd0;
        b_sign = 'd0;
        c_sign = 'd0;
        case (c_dtype)
            FP32: begin
                c_mant[MANT_FP32:0]  = (c_subnormal[0] == 'b1) ? {1'b0, c[MANT_FP32-1:0]} : {1'b1, c[MANT_FP32-1:0]};
                c_exp[EXP_FP32-1:0]  = (c_subnormal[0] == 'b1) ? 'd1 : c[EXP_FP32+MANT_FP32-1:MANT_FP32];
                c_sign[0] = c[EXP_FP32+MANT_FP32];
            end
            FP16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    c_mant[i*16+:MANT_FP16+1] = (c_subnormal[i] == 'b1) ? {1'b0, c[MANT_FP16-1+i*16-:MANT_FP16]} : {1'b1, c[MANT_FP16-1+i*16-:MANT_FP16]};
                    c_exp[i*5+:EXP_FP16]      = (c_subnormal[i] == 'b1) ? 'd1 : c[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16];
                    c_sign[i] = c[EXP_FP16+MANT_FP16+i*16];
                end
            end
            BF16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    c_mant[i*16+:MANT_BF16+1] = (c_subnormal[i] == 'b1) ? 8'd0 : {1'b1, c[MANT_BF16-1+i*16-:MANT_BF16]};
                    c_exp[i*10+:EXP_BF16]   = (c_subnormal[i] == 'b1) ? 'd1 : c[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16];
                    c_sign[i] = c[EXP_BF16+MANT_BF16+i*16];
                end
            end
            FP8: begin
                for (int i = 0; i < 4; i = i + 1) begin
                    c_mant[i*8+:MANT_FP8+1] = (c_subnormal[i] == 'b1) ? {1'b0, c[MANT_FP8-1+i*8-:MANT_FP8]} : {1'b1, c[MANT_FP8-1+i*8-:MANT_FP8]};
                    c_exp[i*5+:EXP_FP8]   = (c_subnormal[i] == 'b1) ? 'd1 : c[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8];
                    c_sign[i] = c[EXP_FP8+MANT_FP8+i*8];
                end
            end
            default: begin
                c_mant = c;
                c_exp  = 'd0;
                c_sign = 4'b0000;
            end
        endcase
        case (ab_dtype)
            FP32: begin
                a_mant[MANT_FP32:0]  = (a_subnormal[0] == 'b1) ? {1'b0, a[MANT_FP32-1:0]} : {1'b1, a[MANT_FP32-1:0]};
                b_mant[MANT_FP32:0]  = (b_subnormal[0] == 'b1) ? {1'b0, b[MANT_FP32-1:0]} : {1'b1, b[MANT_FP32-1:0]};
                a_exp[EXP_FP32-1:0]  = (a_subnormal[0] == 'b1) ? 'd1 : a[EXP_FP32+MANT_FP32-1:MANT_FP32];
                b_exp[EXP_FP32-1:0]  = (b_subnormal[0] == 'b1) ? 'd1 : b[EXP_FP32+MANT_FP32-1:MANT_FP32];
                a_sign[0] = a[EXP_FP32+MANT_FP32];
                b_sign[0] = b[EXP_FP32+MANT_FP32];
            end
            FP16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_mant[i*16+:MANT_FP16+1] = (a_subnormal[i] == 'b1) ? {1'b0, a[MANT_FP16-1+i*16-:MANT_FP16]} : {1'b1, a[MANT_FP16-1+i*16-:MANT_FP16]};
                    b_mant[i*16+:MANT_FP16+1] = (b_subnormal[i] == 'b1) ? {1'b0, b[MANT_FP16-1+i*16-:MANT_FP16]} : {1'b1, b[MANT_FP16-1+i*16-:MANT_FP16]};
                    a_exp[i*5+:EXP_FP16]      = (a_subnormal[i] == 'b1) ? 'd1 : a[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16];
                    b_exp[i*5+:EXP_FP16]      = (b_subnormal[i] == 'b1) ? 'd1 : b[EXP_FP16+MANT_FP16-1+i*16-:EXP_FP16];
                    a_sign[i] = a[EXP_FP16+MANT_FP16+i*16];
                    b_sign[i] = b[EXP_FP16+MANT_FP16+i*16];
                end
            end
            BF16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_mant[i*16+:MANT_BF16+1] = (a_subnormal[i] == 'b1) ? 8'd0 : {1'b1, a[MANT_BF16-1+i*16-:MANT_BF16]};
                    b_mant[i*16+:MANT_BF16+1] = (b_subnormal[i] == 'b1) ? 8'd0 : {1'b1, b[MANT_BF16-1+i*16-:MANT_BF16]};
                    a_exp[i*10+:EXP_BF16]     = (a_subnormal[i] == 'b1) ? 'd1 : a[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16];
                    b_exp[i*10+:EXP_BF16]     = (b_subnormal[i] == 'b1) ? 'd1 : b[EXP_BF16+MANT_BF16-1+i*16-:EXP_BF16];
                    a_sign[i] = a[EXP_BF16+MANT_BF16+i*16];
                    b_sign[i] = b[EXP_BF16+MANT_BF16+i*16];
                end
            end
            FP8: begin
                for (int i = 0; i < 4; i = i + 1) begin
                    a_mant[i*8+:MANT_FP8+1] = (a_subnormal[i] == 'b1) ? {1'b0, a[MANT_FP8-1+i*8-:MANT_FP8]} : {1'b1, a[MANT_FP8-1+i*8-:MANT_FP8]};
                    b_mant[i*8+:MANT_FP8+1] = (b_subnormal[i] == 'b1) ? {1'b0, b[MANT_FP8-1+i*8-:MANT_FP8]} : {1'b1, b[MANT_FP8-1+i*8-:MANT_FP8]};
                    a_exp[i*5+:EXP_FP8]     = (a_subnormal[i] == 'b1) ? 'd1 : a[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8];
                    b_exp[i*5+:EXP_FP8]     = (b_subnormal[i] == 'b1) ? 'd1 : b[EXP_FP8+MANT_FP8-1+i*8-:EXP_FP8];
                    a_sign[i] = a[EXP_FP8+MANT_FP8+i*8];
                    b_sign[i] = b[EXP_FP8+MANT_FP8+i*8];
                end
            end
            default: begin
                a_mant = a;
                b_mant = b;
                a_exp  = 4'b0000;
                b_exp  = 4'b0000;
                a_sign = 4'b0000;
                b_sign = 4'b0000;
            end
        endcase
    end

endmodule
