import fma_pkg::*;
module addend_aligner (
    input logic [ 3:0] mode,
    input logic [ 2:0] ab_dtype,
    input logic [31:0] mant_a,          // m+1
    input logic [27:0] shift_amount_a,  // e+2
    input logic [ 1:0] lshift_stop_a,   // shift left exceed
    input logic [ 1:0] rshift_stop_a,   // shift right exceed

    output logic [74:0] postalign_mant_a,  // 3m+5
    output logic [ 1:0] sticky_a
);

    localparam SFT_WIDTH_ADDEND_FP32 = 7;
    localparam SFT_WIDTH_ADDEND_FP16 = 6;
    localparam SFT_WIDTH_ADDEND_BF16 = 6;
    localparam SFT_WIDTH_PROD_FP8 = 5;
    localparam SFT_WIDTH_PROD_FP16 = 6;
    localparam SFT_WIDTH_PROD_BF16 = 6;

    logic [23:0] shift_out;  // m+1, temporary variable

    always_comb begin
        postalign_mant_a = 'd0;
        shift_out = 'd0;

        unique case (1'b1)
            (mode == STANDARD_FP32): begin
                {postalign_mant_a[3*MANT_FP32+4:0], shift_out[MANT_FP32:0]} = rshift_stop_a[0] ? {{(3*MANT_FP32+5){1'b0}}, mant_a[MANT_FP32:0]} :
                    {mant_a[MANT_FP32:0], {(3*MANT_FP32+5){1'b0}}} >> ((lshift_stop_a[0])? 0 : shift_amount_a[SFT_WIDTH_ADDEND_FP32-1:0]);
            end

            (mode == STANDARD_FP16): begin
                for (int i = 0; i < 2; i++) begin
                    {postalign_mant_a[(3*MANT_FP16+5)*i+:3*MANT_FP16+5], shift_out[MANT_FP16:0]} = rshift_stop_a[i] ? {{(3*MANT_FP16+5){1'b0}}, mant[MANT_FP16:0]} :
                        {mant_a[16*i+:MANT_FP16+1], {(3*MANT_FP16+5){1'b0}}} >> ((lshift_stop_a[i])? 0 : shift_amount_a[SFT_WIDTH_ADDEND_FP16*i+:SFT_WIDTH_ADDEND_FP16]);
                end
            end

            (mode == STANDARD_BF16): begin
                for (int i = 0; i < 2; i++) begin
                    {postalign_mant_a[(3*MANT_BF16+5)*i+:3*MANT_BF16+5], shift_out[MANT_BF16:0]} = rshift_stop_a[i] ? {{(3*MANT_BF16+5){1'b0}}, mant[MANT_BF16:0]} :
                        {mant_a[16*i+:MANT_BF16+1], {(3*MANT_BF16+5){1'b0}}}  >> ((lshift_stop_a[i])? 0 : shift_amount_a[SFT_WIDTH_ADDEND_BF16*i+:SFT_WIDTH_ADDEND_BF16]);
                end
            end

            (mode inside {MIXED_FP16_FP32, MIXED_BF16_FP32}): begin
                {postalign_mant_a[3*MANT_FP32+5:0], shift_out[MANT_FP32:0]} = rshift_stop_a[0] ? {{(3*MANT_FP32+6){1'b0}}, mant[MANT_FP32:0]} : 
                        {mant_a[MANT_FP32:0], {(3*MANT_FP32+6){1'b0}}} >> ((lshift_stop_a[0])? 0 : shift_amount_a[SFT_WIDTH_ADDEND_FP32-1:0] );
            end

            (mode == MIXED_FP8_FP16): begin
                {postalign_mant_a[3*MANT_FP16+6:0], shift_out[MANT_FP16:0]} = rshift_stop_a[0] ? {{(3*MANT_FP16+7){1'b0}}, mant[MANT_FP16:0]} :
                    {mant_a[MANT_FP16:0], {(3*MANT_FP16+7){1'b0}}} >> ((lshift_stop_a[0])? 0 : shift_amount_a[SFT_WIDTH_ADDEND_FP16-1:0]);

            end

            (mode == MIXED_FP8_BF16): begin
                {postalign_mant_a[3*MANT_BF16+6:0], shift_out[MANT_BF16:0]} = rshift_stop_a[0] ? {{(3*MANT_BF16+7){1'b0}}, mant[MANT_BF16:0]} :
                    {mant_a[MANT_BF16:0], {(3*MANT_BF16+7){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[SFT_WIDTH_ADDEND_BF16-1:0]);

            end

            (mode == MIXED_INT4 || mode == MIXED_INT8): begin
                postalign_mant_a = {43'd0, mant_a};
                shift_out = 'd0;
            end

            default: begin
                postalign_mant_a = 'dx;
                shift_out = 'dx;
            end
        endcase
    end

    always_comb begin
        sticky_a = 'd0;
        if (mode == STANDARD_FP16) begin
            for (int i = 0; i < 2; i++) begin
                sticky_a[i] = |shift_out[i*(MANT_FP16+1)+:MANT_FP16+1];
            end
        end else if (mode == STANDARD_BF16) begin
            for (int i = 0; i < 2; i++) begin
                sticky_a[i] = |shift_out[i*(MANT_BF16+1)+:MANT_BF16+1];
            end
        end else begin
            sticky_a[0] = |shift_out;
        end
    end

endmodule
