import fma_pkg::*;
module adder_tree (
    input logic       mix,
    input logic [2:0] c_dtype,
    input logic [2:0] ab_dtype,
    input logic [3:0] mode,
    input logic [3:0] a_sign,
    input logic [3:0] b_sign,

    // aligner
    input  logic [19:0] shift_amount_prod,
    input  logic [ 3:0] rshift_stop_prod,
    output logic [ 3:0] sticky_prod,

    // mul
    input logic [17:0] mul_99_result_i   [1:0],
    input logic [ 9:0] mul_55_result_i   [1:0],
    input logic [13:0] mul_95_result_i   [3:0],
    input logic [35:0] mul_24_12_result_i,

    output logic [2*MANT_FP32+4:0] pp[0:1]
);

    localparam FP8_PROD = 2 * MANT_FP8 + 2;  // 6
    localparam FP16_PROD = 2 * MANT_FP16 + 2;  // 22
    localparam BF16_PROD = 2 * MANT_BF16 + 2;  // 16
    localparam SFT_WIDTH_PROD_FP8 = 5;
    localparam SFT_WIDTH_PROD_FP16 = 6;
    localparam SFT_WIDTH_PROD_BF16 = 6;
    localparam FP16_POSTALIGN = 2 * MANT_FP16 + 4;
    localparam BF16_POSTALIGN = 2 * MANT_BF16 + 4;
    localparam FP32_POSTALIGN = 2 * MANT_FP32 + 4;

    logic [              24:0] csa_42_i_s0    [1:0] [3:0];
    logic [              24:0] csa_42_o_s0    [1:0] [1:0];
    logic [              43:0] mant_prod;
    logic [              99:0] postalign_prod;
    logic [FP16_POSTALIGN+1:0] csa_42_i_s1    [3:0]; // FP16_POSTALIGN + 2, 2bit for carry in
    logic [FP16_POSTALIGN+1:0] csa_42_o_s1    [1:0];
    logic [  FP32_POSTALIGN:0] csa_32_i_s2    [2:0];
    logic [  FP32_POSTALIGN:0] csa_32_o_s2    [1:0]; // FP32_POSTALIGN + 1, 1bit for carry in

    // 4-2 compressor s0
    always_comb begin
        csa_42_i_s0 = '{default: 'd0};
        unique case (1'b1)
            (ab_dtype == INT4): begin
                for (int i = 0; i < 2; i++) begin
                    csa_42_i_s0[i][0] = $signed(mul_99_result_i[i]);
                    csa_42_i_s0[i][1] = $signed(mul_55_result_i[i]);
                    csa_42_i_s0[i][2] = $signed(mul_95_result_i[2*i]);
                    csa_42_i_s0[i][3] = $signed(mul_95_result_i[2*i+1]);
                end
            end
            (ab_dtype == INT8): begin
                for (int i = 0; i < 2; i++) begin
                    csa_42_i_s0[i][0] = $signed(mul_99_result_i[i]);
                    csa_42_i_s0[i][2] = $signed(mul_95_result_i[2*i]);
                    csa_42_i_s0[i][3] = $signed(mul_95_result_i[2*i+1] << 4);
                end
            end
            ((ab_dtype == FP16) || (ab_dtype == FP32)): begin
                for (int i = 0; i < 2; i++) begin
                    csa_42_i_s0[i][0] = $signed(mul_99_result_i[i] << 8);
                    csa_42_i_s0[i][1] = $signed(mul_55_result_i[i]);
                    csa_42_i_s0[i][2] = $signed(mul_95_result_i[2*i] << 4);
                    csa_42_i_s0[i][3] = $signed(mul_95_result_i[2*i+1] << 4);
                end
            end
            default: begin
                csa_42_i_s0 = '{default: 'd0};
            end
        endcase
    end

    // product aligner
    always_comb begin
        mant_prod = 'd0;
        unique case (1'b1)
            (mix && (ab_dtype == FP8)): begin
                for (int i = 0; i < 2; i++) begin
                    mant_prod[2*i*FP8_PROD+:FP8_PROD] = mul_55_result_i[i][0+:FP8_PROD];
                    mant_prod[(2*i+1)*FP8_PROD+:FP8_PROD] = mul_95_result_i[2*i][0+:FP8_PROD];
                end
            end
            (mix && (ab_dtype == FP16)): begin
                for (int i = 0; i < 2; i++) begin
                    mant_prod[i*FP16_PROD +: FP16_PROD] = csa_42_o_s0[i][0][FP16_PROD-1:0] + {csa_42_o_s0[i][1][FP16_PROD-2:0], 1'b0};
                end
            end
            (mix && (ab_dtype == BF16)): begin
                for (int i = 0; i < 2; i++) begin
                    mant_prod[i*BF16_PROD +: BF16_PROD] = csa_42_o_s0[i][0][BF16_PROD-1:0] + {csa_42_o_s0[i][1][BF16_PROD-2:0], 1'b0};
                end
            end
            default: begin
                mant_prod = 'd0;
            end
        endcase
    end

    // 4-2 compressor s1
    // only for mixed fp8 fp16/bf16 mode and mixed int4/int8 int32 mode
    always_comb begin
        csa_42_i_s1 = '{default: 'd0};
        unique case (mode)
            MIXED_INT4, MIXED_INT8: begin
                csa_42_i_s1[0] = $signed(csa_42_i_s0[0][0]);
                csa_42_i_s1[1] = $signed({csa_42_i_s0[0][1], 1'd0});
                csa_42_i_s1[2] = $signed(csa_42_i_s0[1][0]);
                csa_42_i_s1[3] = $signed({csa_42_i_s0[0][1], 1'd0});
            end
            MIXED_FP8_FP16: begin
                for (int i = 0; i < 4; i++) begin
                    csa_42_i_s1[i] = {2'd0, postalign_prod[i*FP16_POSTALIGN+:FP16_POSTALIGN]};
                    if (a_sign[i] ^ b_sign[i]) begin
                        // csa_42_i_s1[i] = sticky_prod[i] ? ~csa_42_i_s1[i] : ~csa_42_i_s1[i] + 'd1;
                        // move add 1 to 3-2 csa
                        csa_42_i_s1[i] = ~csa_42_i_s1[i];
                    end
                end
            end
            MIXED_FP8_BF16: begin
                for (int i = 0; i < 4; i++) begin
                    csa_42_i_s1[i] = postalign_prod[i*BF16_POSTALIGN+:BF16_POSTALIGN];
                    if (a_sign[i] ^ b_sign[i]) begin
                        // csa_42_i_s1[i] = sticky_prod[i] ? ~csa_42_i_s1[i] : ~csa_42_i_s1[i] + 'd1;
                        // move add 1 to 3-2 csa
                        csa_42_i_s1[i] = ~csa_42_i_s1[i];
                    end
                end
            end
            default: begin
                csa_42_i_s1 = '{default: 'd0};
            end
        endcase
    end

    // 3-2 compressor s2
    always_comb begin
        logic [2:0] sign;
        sign = 'd0;
        unique case (mode)
            MIXED_FP8_FP16, MIXED_FP8_BF16: begin
                csa_32_i_s2[0] = csa_42_o_s1[0];
                csa_32_i_s2[1] = {csa_42_o_s1[1], 1'b0};
                for (int i = 0; i < 4; i++) begin
                    if (a_sign[i] ^ b_sign[i] & (~sticky_prod[i])) begin
                        sign = sign + 'd1;
                    end
                end
                csa_32_i_s2[2] = sign;
            end
            MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                for (int i = 0; i < 2; i++) begin
                    csa_32_i_s2[i] = postalign_prod[i*FP32_POSTALIGN+:FP32_POSTALIGN];
                    if (a_sign[i] ^ b_sign[i]) begin
                        csa_32_i_s2[i] = ~csa_32_i_s2[i];
                        if (~sticky_prod[i]) begin
                            sign = sign + 'd1;
                        end
                    end
                end
                csa_32_i_s2[2] = sign;
            end
            STANDARD_FP32: begin
                csa_32_i_s2[0] = csa_42_o_s0[0][0][FP16_PROD-1:0] + {csa_42_o_s0[0][1][FP16_PROD-2:0], 1'b0};
                csa_32_i_s2[1] = (csa_42_o_s0[1][0][FP16_PROD-1:0] + {csa_42_o_s0[1][1][FP16_PROD-2:0], 1'b0}) << 12;
                csa_32_i_s2[2] = mul_24_12_result_i;
            end
        endcase
    end

    // pp
    always_comb begin
        unique case (mode)
            MIXED_FP8_FP16, MIXED_FP8_BF16, MIXED_FP16_FP32, MIXED_BF16_FP32, STANDARD_FP32: begin
                pp[0] = csa_32_o_s2[0];
                pp[1] = {csa_32_o_s2[1], 1'b0};
            end
            STANDARD_FP16: begin
                pp[0] = {csa_42_o_s0[1][0][FP16_PROD-1:0], csa_42_o_s0[0][0][FP16_PROD-1:0]};
                pp[1] = {
                    csa_42_o_s0[1][1][FP16_PROD-2:0], 1'd0, csa_42_o_s0[0][1][FP16_PROD-2:0], 1'd0
                };
            end
            STANDARD_BF16: begin
                pp[0] = {csa_42_o_s0[1][0][BF16_PROD-1:0], csa_42_o_s0[0][0][BF16_PROD]};
                pp[1] = {csa_42_o_s0[1][1][BF16_PROD-2:0], 1'd0, csa_42_o_s0[0][1][BF16_POSTALIGN-2:0],1'd0};
            end
            MIXED_INT4, MIXED_INT8: begin
                pp[0] = $signed(csa_42_o_s1[0]);
                pp[1] = $signed({csa_42_o_s1[1], 1'd0});
            end
        endcase
    end

    genvar i;
    generate
        for (i = 0; i < 2; i++) begin
            csa_42 #(
                .width(25)
            ) u_csa_42_s0 (
                .i0   (csa_42_i_s0[i][0]),
                .i1   (csa_42_i_s0[i][1]),
                .i2   (csa_42_i_s0[i][2]),
                .i3   (csa_42_i_s0[i][3]),
                .cin  (),
                .sum  (csa_42_o_s0[i][0]),
                .carry(csa_42_o_s0[i][1]),
                .cout ()
            );
        end
    endgenerate

    csa_42 #(
        .width(FP16_POSTALIGN + 2)
    ) u_csa_42 (
        .i0   (csa_42_i_s1[0]),
        .i1   (csa_42_i_s1[1]),
        .i2   (csa_42_i_s1[2]),
        .i3   (csa_42_i_s1[3]),
        .cin  (),
        .sum  (csa_42_o_s1[0]),
        .carry(csa_42_o_s1[1]),
        .cout ()
    );

    csa_32 #(
        .width(FP32_POSTALIGN + 1)
    ) u_csa_32 (
        .i0(csa_32_i_s2[0]),
        .i1(csa_32_i_s2[1]),
        .i2(csa_32_i_s2[3]),
        .s (csa_32_o_s2[0]),
        .c (csa_32_o_s2[1])
    );

    product_aligner u_product_aligner (
        .mode             (mode),
        .mant_prod        (mant_prod),
        .shift_amount_prod(shift_amount_prod),
        .rshift_stop_prod (rshift_stop_prod),
        .postalign_prod   (postalign_prod),
        .sticky_prod      (sticky_prod)
    );

endmodule
