import fma_pkg::*;
module aligner (
    input logic [ 3:0] mode,
    input logic        mix,
    input logic [ 2:0] c_dtype,
    input logic [ 2:0] ab_dtype,
    input logic [19:0] exp_a,
    input logic [19:0] exp_b,
    input logic [19:0] exp_c,

    output logic [19:0] postalign_exp, // e+2, Two bits are added including the sign bit, biased representation (bias based on addend format)
    output logic [11:0] shift_amount_a,
    output logic [19:0] shift_amount_prod,
    output logic [1:0] lshift_stop_a,  // shift left exceed
    output logic [1:0] rshift_stop_a,  // shift right exceed
    output logic [3:0] rshift_stop_prod

);

    /*
    ---------------------------------------------------------------------------------------------------
                              #: normal bit, G: guard bit, S: sticky bit
    ---------------------------------------------------------------------------------------------------
    mant_product:                          ##.############# (2m+2) ###############                       
    mant_a:                                 #.##### (m+1) ####                   |
    mant_a_lshift:     #.##### (m+1) ####GGS                                     |
    mant_a_rshift:     |                   |                                     #.##### (m+1) ####
    mant_a_shiftstop:  |                   |                                     |#.##### (m+1) ####     shift stop!
    offset:            |<----- (m+4) ----->|                                     |                 |
    mant_a_range:      |<----------------------- (3m+5) ------------------------>|                 |
    shift_out:                                                                    |<---- (m+1)---->|
                                                                                   for sticky bits
    */

    /*
    addend sft amt
    -----------------------------------------------------------------
    standard fp16 | 3m+5 = 35 | log2(35) = 6 *2
    standard bf16 | 3m+5 = 26 | log2(26) = 6 *2
    standard fp32 | 3m+5 = 74 | log2(74) = 7 *1
    
    mixed fp8 fp16/bf16  | 3M+7 = 37/28 | log2(37/28) = 6/5
    mixed fp16/bf16 fp32 | 3M+6 = 75    | log2(75) = 7

    product sft amt
    -----------------------------------------------------------------
    mixed fp8 fp16/bf16  | 2M+4 = 24/18 | log2(24/18) = 5 *4
    mixed fp16/bf16 fp32 | 2M+4 = 50    | log2(50) = 6 *2
    */

    localparam SFT_WIDTH_ADDEND_FP32 = 7;
    localparam SFT_WIDTH_ADDEND_FP16 = 6;
    localparam SFT_WIDTH_ADDEND_BF16 = 6;
    localparam SFT_WIDTH_PROD_FP8 = 5;
    localparam SFT_WIDTH_PROD_FP16 = 6;
    localparam SFT_WIDTH_PROD_BF16 = 6;

    logic signed [9:0] shift_amount;  // e+2, temporary variable
    logic signed [9:0] anchor_exp;  // e+2

    always_comb begin
        shift_amount_a = 'd0;
        postalign_exp  = 'd0;
        lshift_stop_a  = 'd0;
        rshift_stop_a  = 'd0;

        unique case (1'b1)
            (!mix && c_dtype == FP32): begin
                shift_amount = exp_b[EXP_FP32-1:0] + exp_a[EXP_FP32-1:0] - exp_c[EXP_FP32-1:0] - BIAS_FP32 + (MANT_FP32 + 4);

                lshift_stop_a[0] = ($signed(shift_amount) < 0);
                rshift_stop_a[0] = ($signed(shift_amount) >= (3 * MANT_FP32 + 5));

                shift_amount_a[SFT_WIDTH_ADDEND_FP32-1:0] = shift_amount[EXP_FP32+1:0];

                postalign_exp[EXP_FP32+1:0] = lshift_stop_a[0] ? exp_c[EXP_FP32-1:0] :
                    (exp_b[EXP_FP32-1:0] + exp_a[EXP_FP32-1:0] - BIAS_FP32 + (MANT_FP32 + 4));
            end

            (!mix && c_dtype == FP16): begin
                for (int i = 0; i < 2; i++) begin
                    shift_amount = exp_b[5*i+:EXP_FP16] + exp_a[5*i+:EXP_FP16] - exp_c[5*i+:EXP_FP16] - BIAS_FP16 + (MANT_FP16 + 4);

                    lshift_stop_a[i] = ($signed(shift_amount) < 0);
                    rshift_stop_a[i] = ($signed(shift_amount) >= (3 * MANT_FP16 + 5));

                    shift_amount_a[i*SFT_WIDTH_ADDEND_FP16+:SFT_WIDTH_ADDEND_FP16] = shift_amount[EXP_FP16+1:0];

                    postalign_exp[(EXP_FP16+2)*i+:EXP_FP16+2] = lshift_stop_a[i] ? exp_c[5*i+:EXP_FP16] :
                        (exp_b[5*i+:EXP_FP16] + exp_a[5*i+:EXP_FP16] - BIAS_FP16 + (MANT_FP16 + 4));
                end
            end

            (!mix && c_dtype == BF16): begin
                for (int i = 0; i < 2; i++) begin
                    shift_amount = exp_b[10*i+:EXP_BF16] + exp_a[10*i+:EXP_BF16] - exp_c[10*i+:EXP_BF16] - BIAS_BF16 + (MANT_BF16 + 4);

                    lshift_stop_a[i] = ($signed(shift_amount) < 0);
                    rshift_stop_a[i] = ($signed(shift_amount) >= (3 * MANT_BF16 + 5));

                    shift_amount_a[i*SFT_WIDTH_ADDEND_BF16+:SFT_WIDTH_ADDEND_BF16] = shift_amount[EXP_BF16+1:0];

                    postalign_exp[(EXP_BF16+2)*i+:EXP_BF16+2] = lshift_stop_a[i] ? exp_c[10*i+:EXP_BF16] :
                        (exp_b[10*i+:EXP_BF16] + exp_a[10*i+:EXP_BF16] - BIAS_BF16 + (MANT_BF16 + 4));
                end
            end

            (mix && c_dtype == FP32): begin  // mode == MIXED_FP16_FP32 || mode == MIXED_BF16_FP32
                shift_amount = anchor_exp - exp_c[EXP_FP32-1:0] + BIAS_FP32 + (MANT_FP32 + 4);

                lshift_stop_a[0] = ($signed(shift_amount) < 0);
                rshift_stop_a[0] = ($signed(shift_amount) >= (3 * MANT_FP32 + 6));

                shift_amount_a[SFT_WIDTH_ADDEND_FP32-1:0] = shift_amount[EXP_FP32+1:0];

                postalign_exp[EXP_FP32+1:0] = lshift_stop_a[0] ? exp_c[EXP_FP32-1:0] : (anchor_exp + BIAS_FP32 + (MANT_FP32 + 4));
            end

            (mix && c_dtype == FP16): begin  // mode == MIXED_FP8_FP16
                shift_amount = anchor_exp - exp_c[EXP_FP16-1:0] + BIAS_FP16 + (MANT_FP16 + 4);

                lshift_stop_a[0] = ($signed(shift_amount) < 0);
                rshift_stop_a[0] = ($signed(shift_amount) >= (3 * MANT_FP16 + 7));

                shift_amount_a[SFT_WIDTH_ADDEND_FP16-1:0] = shift_amount[EXP_FP16+1:0];

                postalign_exp[EXP_FP16+1:0] = lshift_stop_a[0] ? exp_c[EXP_FP16-1:0] : (anchor_exp + BIAS_FP16 + (MANT_FP16 + 4));
            end

            (mix && c_dtype == BF16): begin  // mode == MIXED_FP8_BF16
                shift_amount = anchor_exp - exp_c[EXP_BF16-1:0] + BIAS_BF16 + (MANT_BF16 + 4);

                lshift_stop_a[0] = ($signed(shift_amount) < 0);
                rshift_stop_a[0] = ($signed(shift_amount) >= (3 * MANT_BF16 + 7));

                shift_amount_a[SFT_WIDTH_ADDEND_BF16-1:0] = shift_amount[EXP_BF16+1:0];

                postalign_exp[EXP_BF16+1:0] = lshift_stop_a[0] ? exp_c[EXP_BF16-1:0] : (anchor_exp + BIAS_BF16 + (MANT_BF16 + 4));
            end

            default: begin
                shift_amount_a = 'dx;
                lshift_stop_a  = 'dx;
                rshift_stop_a  = 'dx;
                postalign_exp  = 'dx;
            end
        endcase
    end


    // comparater: find the anchor product
    logic [9:0] ab_exp[0:3];
    always_comb begin
        for (int i = 0; i < 4; i++) begin
            ab_exp[i] = 'd0;
        end
        case (ab_dtype)
            FP16:
            for (int i = 0; i < 2; i++) begin
                ab_exp[i] = exp_a[5*i+:EXP_FP16] + exp_b[5*i+:EXP_FP16];
            end
            BF16:
            for (int i = 0; i < 2; i++) begin
                ab_exp[i] = exp_a[10*i+:EXP_BF16] + exp_b[10*i+:EXP_BF16];
            end
            FP8:
            for (int i = 0; i < 4; i++) begin
                ab_exp[i] = exp_a[5*i+:EXP_FP8] + exp_b[5*i+:EXP_FP8];
            end
            default:
            for (int i = 0; i < 4; i++) begin
                ab_exp[i] = 'dx;
            end
        endcase
    end

    always_comb begin
        shift_amount_prod = 20'd0;
        rshift_stop_prod  = 2'd0;

        unique case (1'b1)
            (mode == MIXED_FP16_FP32): begin
                if (ab_exp[0] >= ab_exp[1]) begin
                    anchor_exp = exp_a[0+:EXP_FP16] + exp_b[0+:EXP_FP16] - BIAS_FP16 - BIAS_FP16;
                end else begin
                    anchor_exp = exp_a[5+:EXP_FP16] + exp_b[5+:EXP_FP16] - BIAS_FP16 - BIAS_FP16;
                end
                for (int i = 0; i < 2; i++) begin
                    shift_amount_prod[i*SFT_WIDTH_PROD_FP16+:SFT_WIDTH_PROD_FP16] = anchor_exp + BIAS_FP16 + BIAS_FP16 - exp_a[5*i+:EXP_FP16] - exp_b[5*i+:EXP_FP16];
                    rshift_stop_prod[i] =
                        $signed(shift_amount_prod[i*SFT_WIDTH_PROD_FP16+:SFT_WIDTH_PROD_FP16]) >=
                        (2 * MANT_FP32 + 4);
                end
            end

            (mode == MIXED_BF16_FP32): begin
                if (ab_exp[0] >= ab_exp[1]) begin
                    anchor_exp = exp_a[0+:EXP_BF16] + exp_b[0+:EXP_BF16] - BIAS_BF16 - BIAS_BF16;
                end else begin
                    anchor_exp = exp_a[10+:EXP_BF16] + exp_b[10+:EXP_BF16] - BIAS_BF16 - BIAS_BF16;
                end
                for (int i = 0; i < 2; i++) begin
                    shift_amount_prod[i*SFT_WIDTH_ADDEND_BF16+:SFT_WIDTH_PROD_BF16] = anchor_exp + BIAS_BF16 + BIAS_BF16 - exp_a[10*i+:EXP_BF16] - exp_b[10*i+:EXP_BF16];
                    rshift_stop_prod[i] =
                        $signed(shift_amount_prod[i*SFT_WIDTH_ADDEND_BF16+:SFT_WIDTH_PROD_BF16]) >=
                        (2 * MANT_FP32 + 4);
                end
            end

            (mode inside {MIXED_FP8_FP16, MIXED_FP8_BF16}): begin
                unique case (1'b1)
                    ((ab_exp[0] >= ab_exp[1]) && (ab_exp[0] >= ab_exp[2]) && (ab_exp[0] >= ab_exp[3])):begin
                        anchor_exp = exp_a[0+:EXP_FP8] + exp_b[0+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end
                    ((ab_exp[1] >= ab_exp[0]) && (ab_exp[1] >= ab_exp[2]) && (ab_exp[1] >= ab_exp[3] )):begin
                        anchor_exp = exp_a[5+:EXP_FP8] + exp_b[5+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end
                    ((ab_exp[2] >= ab_exp[0]) && (ab_exp[2] >= ab_exp[1]) && (ab_exp[2] >= ab_exp[3] )):begin
                        anchor_exp = exp_a[10+:EXP_FP8] + exp_b[10+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end
                    ((ab_exp[3] >= ab_exp[0]) && (ab_exp[3] >= ab_exp[1]) && (ab_exp[3] >= ab_exp[2] )):begin
                        anchor_exp = exp_a[15+:EXP_FP8] + exp_b[15+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end
                    default: begin
                        anchor_exp = 'dx;
                    end
                endcase
                for (int i = 0; i < 4; i++) begin
                    shift_amount_prod[i*SFT_WIDTH_PROD_FP8+:SFT_WIDTH_PROD_FP8] = anchor_exp + BIAS_FP8 + BIAS_FP8 - exp_a[5*i+:EXP_FP8] - exp_b[5*i+:EXP_FP8];
                    rshift_stop_prod[i] =
                        $signed(shift_amount_prod[i*SFT_WIDTH_PROD_FP8+:SFT_WIDTH_PROD_FP8]) >=
                        ((mode == MIXED_FP8_FP16) ? (2 * MANT_FP16 + 4) : (2 * MANT_BF16 + 4));
                end
            end

            default: begin
                shift_amount_prod = 20'dx;
                anchor_exp = 10'dx;
                rshift_stop_prod = 2'dx;
            end
        endcase
    end

endmodule
