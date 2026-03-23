import fma_pkg::*;
module lza (
    input  logic [3*MANT_FP32+5:0] result,
    input  logic [            3:0] mode,
    output logic [           11:0] loc,
    output logic [            1:0] no_one
);
    logic [          3*MANT_FP32+5:0] segment_1;
    logic [          3*MANT_FP16+4:0] segment_2        [1:0];
    logic [$clog2(3*MANT_FP32+6)-1:0] loc_segment_1;
    logic [$clog2(3*MANT_FP16+5)-1:0] loc_segment_2    [1:0];
    logic                             no_one_segment_1;
    logic [                      1:0] no_one_segment_2;

    always_comb begin
        segment_1 = 'd0;
        segment_2 = '{default: 'd0};
        unique case (mode)
            STANDARD_FP16: begin
                segment_2[0] = result[0+:3*MANT_FP16+5];
                segment_2[1] = result[3*MANT_FP16+5+:3*MANT_FP16+5];
            end
            STANDARD_BF16: begin
                segment_2[0] = {
                    result[0+:3*MANT_BF16+5], {(3 * MANT_FP16 + 5 - (3 * MANT_BF16 + 5)) {1'b0}}
                };
                segment_2[1] = {
                    result[3*MANT_BF16+5+:3*MANT_BF16+5],
                    {(3 * MANT_FP16 + 5 - (3 * MANT_BF16 + 5)) {1'b0}}
                };
            end
            STANDARD_FP32: begin
                segment_1 = {result[0+:3*MANT_FP32+5], 1'b0};
            end
            MIXED_FP8_FP16: begin
                segment_1 = {
                    result[0+:3*MANT_FP16+7], {(3 * MANT_FP32 + 6 - (3 * MANT_FP16 + 7)) {1'b0}}
                };
            end
            MIXED_FP8_BF16: begin
                segment_1 = {
                    result[0+:3*MANT_BF16+7], {(3 * MANT_FP32 + 6 - (3 * MANT_BF16 + 7)) {1'b0}}
                };
            end
            MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                segment_1 = result;
            end
            default: begin
                segment_1 = 'dx;
                segment_2 = '{default: 'dx};
            end
        endcase
    end

    always_comb begin
        loc = 'd0;
        no_one = 'd0;
        unique case (mode)
            STANDARD_FP16, STANDARD_BF16: begin
                loc[0+:6] = loc_segment_2[0];
                loc[6+:6] = loc_segment_2[1];
                no_one = no_one_segment_2;
            end
            STANDARD_FP32, MIXED_FP8_FP16, MIXED_FP8_BF16, MIXED_FP16_FP32, MIXED_BF16_FP32: begin
                loc = loc_segment_1;
                no_one = no_one_segment_1;
            end
            default: begin
                loc = 'dx;
                no_one = 'dx;
            end
        endcase
    end

    lod #(
        .LEN(3 * MANT_FP32 + 6)
    ) u_lod_segment_1 (
        .in_i       (segment_1),
        .first_one_o(loc_segment_1),
        .no_ones_o  (no_one_segment_1)
    );

    lod #(
        .LEN(3 * MANT_FP16 + 5)
    ) u_lod_segment_2_0 (
        .in_i       (segment_2[0]),
        .first_one_o(loc_segment_2[0]),
        .no_ones_o  (no_one_segment_1[0])
    );

    lod #(
        .LEN(3 * MANT_FP16 + 5)
    ) u_lod_segment_2_1 (
        .in_i       (segment_2[1]),
        .first_one_o(loc_segment_2[1]),
        .no_ones_o  (no_one_segment_1[1])
    );

endmodule
