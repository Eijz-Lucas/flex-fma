import fma_pkg::*;
module final_adder (
    input logic [            3:0] mode,
    input logic [            3:0] a_sign,
    input logic [            3:0] b_sign,
    input logic [            3:0] c_sign,
    input logic [3*MANT_FP32+6:0] addend_sum[0:1],

    output logic [3*MANT_FP32+5:0] result,
    output logic [            1:0] result_sign
);

    logic [3*MANT_FP32+6:0] result_mant;

    assign result_mant = addend_sum[0] + addend_sum[1];

    always_comb begin
        unique case (mode)
            STANDARD_FP16: begin
                result[0 +: 3*MANT_FP16+5] = result_mant[3*MANT_FP16+5] ? ~result_mant[0 +: 3*MANT_FP16+6] + 'd1 : result_mant[0 +: 3*MANT_FP16+5];
                result[3*MANT_FP16+5 +: 3*MANT_FP16+5] = result_mant[2*(3*MANT_FP16+6)] ? ~result_mant[3*MANT_FP16+7 +: 3*MANT_FP16+6] + 'd1 : result_mant[3*MANT_FP16+7 +: 3*MANT_FP16+5];
                result_sign[0] = (a_sign[0] ^ b_sign[0] ^ c_sign[0]) ? (result_mant[3*MANT_FP16+5] ? a_sign[0] : ~a_sign[0]) : a_sign[0];
                result_sign[1] = (a_sign[1] ^ b_sign[1] ^ c_sign[1]) ? (result_mant[2*(3*MANT_FP16+6)] ? a_sign[1] : ~a_sign[1]) : a_sign[1];
            end
            STANDARD_BF16: begin
                result[0 +: 3*MANT_BF16+5] = result_mant[3*MANT_BF16+5] ? ~result_mant[0 +: 3*MANT_BF16+6] + 'd1 : result_mant[0 +: 3*MANT_BF16+5];
                result[3*MANT_BF16+5 +: 3*MANT_BF16+5] = result_mant[2*(3*MANT_BF16+6)] ? ~result_mant[3*MANT_BF16+7 +: 3*MANT_BF16+6] + 'd1 : result_mant[3*MANT_BF16+7 +: 3*MANT_BF16+5];
                result_sign[0] = (a_sign[0] ^ b_sign[0] ^ c_sign[0]) ? (result_mant[3*MANT_BF16+5] ? a_sign[0] : ~a_sign[0]) : a_sign[0];
                result_sign[1] = (a_sign[1] ^ b_sign[1] ^ c_sign[1]) ? (result_mant[2*(3*MANT_BF16+6)] ? a_sign[1] : ~a_sign[1]) : a_sign[1];
            end
            STANDARD_FP32: begin
                result[0+:3*MANT_FP32+5] = result_mant[3*MANT_FP32+6] ? ~result_mant[0+:3*MANT_BF16+6] + 'd1 : result_mant[0+:3*MANT_FP32+5];
                result_sign[0] = (a_sign[0] ^ b_sign[0] ^ c_sign[0]) ? (result_mant[3*MANT_FP32+5] ? a_sign[0] : ~a_sign[0]) : a_sign[0];
            end
            MIXED_FP8_FP16, MIXED_FP8_BF16, MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                result = result_mant[3*MANT_FP32+6] ? ~result_mant + 'd1 : result_mant;
                result_sign[0] = result_mant[3*MANT_FP32+6];
            end
            MIXED_INT4, MIXED_INT8: begin
                result = result_mant;
            end
            default: begin
                result = 'dx;
            end
        endcase
    end

endmodule
