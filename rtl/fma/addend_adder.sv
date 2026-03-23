import fpu_pkg::*;
module addend_adder (
    input logic [3*MANT_FP32+5:0] postalign_mant_addend,
    input logic [2*MANT_FP32+4:0] pp[0:1],
    input logic [3:0] a_sign,
    input logic [3:0] b_sign,
    input logic [3:0] c_sign,
    input logic [3:0] mode,
    input logic [1:0] sticky_addend,
    output logic [3*MANT_FP32+6:0] addend_sum[0:1]
);

    logic [3*MANT_FP32+6:0] addend_inv;
    logic [3*MANT_FP32+6:0] csa_32_i   [2:0];
    logic [3*MANT_FP32+6:0] csa_32_o   [1:0];

    always_comb begin
        addend_inv = 'd0;
        unique case (mode)
            STANDARD_FP16: begin
                addend_inv[0 +: 3*MANT_FP16+6] = (a_sign[0] ^ b_sign[0] ^ c_sign[0]) ? ~{1'b0, postalign_mant_addend[3*MANT_FP16+4:0]} : {1'b0, postalign_mant_addend[3*MANT_FP16+4:0]};
                addedn_inv[3*MANT_FP16+7 +: 3*MANT_FP16+6] = (a_sign[1] ^ b_sign[1] ^ c_sign[1]) ? ~{1'b0, postalign_mant_addend[3*MANT_FP16+5 +: 3*MANT_FP16+5]} : {1'b0, postalign_mant_addend[3*MANT_FP16+5 +: 3*MANT_FP16+5]};
            end
            STANDARD_BF16: begin
                addend_inv[0 +: 3*MANT_BF16+6] = (a_sign[0] ^ b_sign[0] ^ c_sign[0]) ? ~{1'b0, postalign_mant_addend[3*MANT_BF16+4:0]} : {1'b0, postalign_mant_addend[3*MANT_BF16+4:0]};
                addedn_inv[3*MANT_BF16+7 +: 3*MANT_BF16+6] = (a_sign[1] ^ b_sign[1] ^ c_sign[1]) ? ~{1'b0, postalign_mant_addend[3*MANT_BF16+5 +: 3*MANT_BF16+5]} : {1'b0, postalign_mant_addend[3*MANT_BF16+5 +: 3*MANT_BF16+5]};
            end
            STANDARD_FP32: begin
                addend_inv[0 +: 3*MANT_FP32+6] = (a_sign[0] ^ b_sign[0] ^ c_sign[0]) ? ~{1'b0, postalign_mant_addend[3*MANT_FP32+4:0]} : {1'b0, postalign_mant_addend[3*MANT_FP32+4:0]};
            end
            MIXED_FP8_FP16, MIXED_FP8_BF16, MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                addend_inv = postalign_mant_addend;
                if (a_sign[0]) begin
                    addend_inv = ~addend_inv;
                end
            end
            MIXED_INT4, MIXED_INT8: begin
                addend_inv = postalign_mant_addend;
            end
            default: begin
                addend_inv = 'dx;
            end
        endcase
    end

    always_comb begin
        csa_32_i[0] = addend_inv;
        unique case (mode)
            STANDARD_FP16: begin
                csa_32_i[1][0+:3*MANT_FP16+6] = pp[0][2*MANT_FP16+1:0];
                csa_32_i[1][3*MANT_FP16+7+:3*MANT_FP16+6] = pp[0][2*MANT_FP16+2+:2*MANT_FP16+2];
                csa_32_i[2][0+:3*MANT_FP16+6] = {
                    pp[1][2*MANT_FP16+1:1],
                    (a_sign[0] ^ b_sign[0] ^ c_sign[0]) & (~sticky_addend[0])
                };
                csa_32_i[2][3*MANT_FP16+7+:3*MANT_FP16+6] = {
                    pp[1][2*MANT_FP16+1:1],
                    (a_sign[1] ^ b_sign[1] ^ c_sign[1]) & (~sticky_addend[1])
                };
            end
            STANDARD_BF16: begin
                csa_32_i[1][0+:3*MANT_BF16+6] = pp[0][2*MANT_BF16+1:0];
                csa_32_i[1][3*MANT_BF16+7+:3*MANT_BF16+6] = pp[0][2*MANT_BF16+2+:2*MANT_BF16+2];
                csa_32_i[2][0+:3*MANT_BF16+6] = {
                    pp[1][2*MANT_BF16+1:1],
                    (a_sign[0] ^ b_sign[0] ^ c_sign[0]) & (~sticky_addend[0])
                };
                csa_32_i[2][3*MANT_BF16+7+:3*MANT_BF16+6] = {
                    pp[1][2*MANT_BF16+1:1],
                    (a_sign[1] ^ b_sign[1] ^ c_sign[1]) & (~sticky_addend[1])
                };
            end
            STANDARD_FP32: begin
                csa_32_i[1][0+:3*MANT_FP32+6] = pp[0][2*MANT_FP32+1:0];
                csa_32_i[2][0+:3*MANT_FP32+6] = {
                    pp[1][2*MANT_FP32+1:1],
                    (a_sign[0] ^ b_sign[0] ^ c_sign[0]) & (~sticky_addend[0])
                };
            end
            MIXED_FP8_FP16, MIXED_FP8_BF16, MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                csa_32_i[1] = pp[0];
                csa_32_i[2] = {pp[1][2*MANT_FP32+4:1], a_sign[0] & (~sticky_addend[0])};
            end
            MIXED_INT4, MIXED_INT8: begin
                csa_32_i[1] = $signed(pp[0]);
                csa_32_i[2] = $signed(pp[1]);
            end
        endcase
    end

    assign addend_sum[0] = csa_32_o[0];
    assign addend_sum[1] = {csa_32_o[1], 1'b0};

    csa_32 #(
        .width(3 * MANT_FP32 + 7)
    ) u_csa_32 (
        .i0(csa_32_i[0]),
        .i1(csa_32_i[1]),
        .i2(csa_32_i[2]),
        .s (csa_32_o[0]),
        .c (csa_32_o[1])
    );

endmodule
