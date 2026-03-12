module aligner import fpu_pkg::*; (
    
    input logic [3:0]       mode,
    input logic             mix,
    input logic [2:0]       c_dtype,
    input logic [2:0]       ab_dtype,
    input logic [19:0]      exp_a,
    input logic [19:0]      exp_b,
    input logic [19:0]      exp_c,                      // e
    
    output logic [27:0]     postalign_exp,              // e+2, Two bits are added including the sign bit, biased representation (bias based on addend format)
    output logic [27:0]     shift_amount_a,             // e+2
    output logic [27:0]     shift_amount_prod,          // e+2
    output logic [3:0]      lshift_stop_a,              // shift left exceed
    output logic [3:0]      rshift_stop_a,              // shift right exceed
    output logic [3:0]      rshift_stop_prod

);

    // ---------------------------------------------------------------------------------------------------
    //                           #: normal bit, G: guard bit, S: sticky bit
    // ---------------------------------------------------------------------------------------------------
    // mant_product:                          ##.############# (2m+2) ###############                       FIXME: consider 2 guard bits on the right
    // mant_a:                                 #.##### (m+1) ####                   |
    // mant_a_lshift:     #.##### (m+1) ####GGS                                     |
    // mant_a_rshift:     |                   |                                     #.##### (m+1) ####
    // mant_a_shiftstop:  |                   |                                     |#.##### (m+1) ####     shift stop!
    // offset:            |<----- (m+4) ----->|                                     |                 |
    // mant_a_range:      |<----------------------- (3m+5) ------------------------>|                 |
    // shift_out:                                                                    |<---- (m+1)---->|
    //                                                                                for sticky bits


    // aligner

    logic signed [9:0] shift_amount;        // e+2, temporary variable
    logic signed [9:0] anchor_exp;          // e+2

    always_comb begin
        shift_amount_a = 28'd0;
        postalign_exp = 28'd0;
        lshift_stop_a = 4'b0;
        rshift_stop_a = 4'b0;

        unique case (1'b1)
            (!mix && c_dtype == FP32): begin
                shift_amount = exp_b[EXP_FP32-1:0] + exp_a[EXP_FP32-1:0] - exp_c[EXP_FP32-1:0] - BIAS_FP32 + (MANT_FP32 + 4);

                lshift_stop_a[0] = ( $signed(shift_amount) < 0 );
                rshift_stop_a[0] = ( $signed(shift_amount) >= (3*MANT_FP32+5) );
                
                shift_amount_a[EXP_FP32+1:0] = shift_amount[EXP_FP32+1:0];
                
                postalign_exp[EXP_FP32+1:0] = lshift_stop_a[0]? exp_c[EXP_FP32-1:0] :
                    (exp_b[EXP_FP32-1:0] + exp_a[EXP_FP32-1:0] - BIAS_FP32 + (MANT_FP32 + 4));
            end

            (!mix && c_dtype == FP16): begin
                for (int i = 0; i < 2; i++) begin
                    shift_amount = exp_b[5*i+:EXP_FP16] + exp_a[5*i+:EXP_FP16] - exp_c[5*i+:EXP_FP16] - BIAS_FP16 + (MANT_FP16 + 4);

                    lshift_stop_a[i] = ( $signed(shift_amount) < 0 );
                    rshift_stop_a[i] = ( $signed(shift_amount) >= (3*MANT_FP16+5) );

                    shift_amount_a[(EXP_FP16+2)*i+:EXP_FP16+2] = shift_amount[EXP_FP16+1:0];
                    
                    postalign_exp[(EXP_FP16+2)*i+:EXP_FP16+2] = lshift_stop_a[i]? exp_c[5*i+:EXP_FP16] :
                        (exp_b[5*i+:EXP_FP16] + exp_a[5*i+:EXP_FP16] - BIAS_FP16 + (MANT_FP16 + 4));
                end
            end

            (!mix && c_dtype == BF16): begin
                for (int i = 0; i < 2; i++) begin
                    shift_amount = exp_b[10*i+:EXP_BF16] + exp_a[10*i+:EXP_BF16] - exp_c[10*i+:EXP_BF16] - BIAS_BF16 + (MANT_BF16 + 4);

                    lshift_stop_a[i] = ( $signed(shift_amount) < 0 );
                    rshift_stop_a[i] = ( $signed(shift_amount) >= (3*MANT_BF16+5) );

                    shift_amount_a[(EXP_BF16+2)*i+:EXP_BF16+2] = shift_amount[EXP_BF16+1:0];
                    
                    postalign_exp[(EXP_BF16+2)*i+:EXP_BF16+2] = lshift_stop_a[i]? exp_c[10*i+:EXP_BF16] :
                        (exp_b[10*i+:EXP_BF16] + exp_a[10*i+:EXP_BF16] - BIAS_BF16 + (MANT_BF16 + 4));
                end
            end

            (!mix && c_dtype == FP8): begin
                for (int i = 0; i < 4; i++) begin
                    shift_amount = exp_b[5*i+:EXP_FP8] + exp_a[5*i+:EXP_FP8] - exp_c[5*i+:EXP_FP8] - BIAS_FP8 + (MANT_FP8 + 4);

                    lshift_stop_a[i] = ( $signed(shift_amount) < 0 );
                    rshift_stop_a[i] = ( $signed(shift_amount) >= (3*MANT_FP8+5) );

                    shift_amount_a[(EXP_FP8+2)*i+:EXP_FP8+2] = shift_amount[EXP_FP8+1:0];
                    
                    postalign_exp[(EXP_FP8+2)*i+:EXP_FP8+2] = lshift_stop_a[i]? exp_c[5*i+:EXP_FP8] :
                        (exp_b[5*i+:EXP_FP8] + exp_a[5*i+:EXP_FP8] - BIAS_FP8 + (MANT_FP8 + 4));
                end
            end

            (mix && c_dtype == FP32): begin           // mode == MIXED_FP16_FP32 || mode == MIXED_BF16_FP32 || mode == MIXED_FP8_FP32
                shift_amount = anchor_exp - exp_c[EXP_FP32-1:0] + BIAS_FP32 + (MANT_FP32 + 4);

                lshift_stop_a[0] = ( $signed(shift_amount) < 0 );
                
                // /* verilator lint_off CASEINCOMPLETE */
                // unique case (ab_dtype)
                //     FP16:   rshift_stop_a[0] = ( $signed(shift_amount) >= ( 4*MANT_FP16 + MANT_FP32+7 ) );      // 4m+M+7, as per figure in product_aligner.sv
                //     BF16:   rshift_stop_a[0] = ( $signed(shift_amount) >= ( 4*MANT_BF16 + MANT_FP32+7 ) );
                //     FP8:    rshift_stop_a[0] = ( $signed(shift_amount) >= ( 27 + MANT_FP32 ) );                 // 27+M, as per figure in product_aligner.sv
                // endcase
                // /* verilator lint_on CASEINCOMPLETE */
                
                // NOTE: Move "right shift stop" detection logic to addend aligner to optimize timing.
                rshift_stop_a[0] = 1'd0;

                shift_amount_a[EXP_FP32+1:0] = shift_amount[EXP_FP32+1:0];
            
                postalign_exp[EXP_FP32+1:0] = lshift_stop_a[0]? exp_c[EXP_FP32-1:0] : (anchor_exp + BIAS_FP32 + (MANT_FP32 + 4));
            end

            (mix && c_dtype == FP16 && ab_dtype == FP8): begin      // mode == MIXED_FP8_FP16
                shift_amount = anchor_exp - exp_c[EXP_FP16-1:0] + BIAS_FP16 + (MANT_FP16 + 4);

                lshift_stop_a[0] = ( $signed(shift_amount) < 0 );
                // rshift_stop_a[0] = ( $signed(shift_amount) >= (27 + MANT_FP16) );   // 27+M, as per figure in product_aligner.sv
                rshift_stop_a[0] = 1'd0;
                
                shift_amount_a[EXP_FP16+1:0] = shift_amount[EXP_FP16+1:0];

                postalign_exp[EXP_FP16+1:0] = lshift_stop_a[0]? exp_c[EXP_FP16-1:0] : (anchor_exp[EXP_FP16+1:0] + BIAS_FP16 + (MANT_FP16 + 4));
            end

            (mix && c_dtype == BF16 && ab_dtype == FP8): begin      // mode == MIXED_FP8_BF16
                shift_amount = anchor_exp - exp_c[EXP_BF16-1:0] + BIAS_BF16 + (MANT_BF16 + 4);

                lshift_stop_a[0] = ( $signed(shift_amount) < 0 );
                // rshift_stop_a[0] = ( $signed(shift_amount) >= (27 + MANT_BF16) );   // 27+M, as per figure in product_aligner.sv
                rshift_stop_a[0] = 1'd0;

                shift_amount_a[EXP_BF16+1:0] = shift_amount[EXP_BF16+1:0];

                postalign_exp[EXP_BF16+1:0] = lshift_stop_a[0]? exp_c[EXP_BF16-1:0] : (anchor_exp + BIAS_BF16 + (MANT_BF16 + 4));
            end

            (mix && c_dtype == INT32): begin
                shift_amount_a = 28'dx;
                lshift_stop_a = 4'dx;
                rshift_stop_a = 4'dx;
                postalign_exp = 28'dx;
            end

        endcase
    end

    
    // comparater: find the anchor product
    logic [9:0] ab_exp [0:3];
    always_comb begin
        for(int i=0; i<4; i++) begin
            ab_exp[i] = 'd0;
        end
        case(ab_dtype)
        FP16:
            for(int i=0; i<2; i++) begin
                ab_exp[i] = exp_a[5*i +: EXP_FP16] + exp_b[5*i +: EXP_FP16];
            end
        BF16: 
            for(int i=0; i<2; i++) begin
                ab_exp[i] = exp_a[10*i +: EXP_BF16] + exp_b[10*i +: EXP_BF16];
            end
        FP8: 
            for(int i=0; i<4; i++) begin
                ab_exp[i] = exp_a[5*i +: EXP_FP8] + exp_b[5*i +: EXP_FP8];
            end
        default:
            for(int i=0; i<4; i++) begin
                ab_exp[i] = 'dx;
            end
        endcase
    end

    always_comb begin
        shift_amount_prod = 28'd0;
        rshift_stop_prod = 4'd0;

        unique case (1'b1)
            (mode == MIXED_FP16_FP32): begin
                // if (exp_a[0+:EXP_FP16] + exp_b[0+:EXP_FP16] >= exp_a[5+:EXP_FP16] + exp_b[5+:EXP_FP16]) begin
                if (ab_exp[0] >= ab_exp[1]) begin
                    anchor_exp = exp_a[0+:EXP_FP16] + exp_b[0+:EXP_FP16] - BIAS_FP16 - BIAS_FP16;
                end else begin
                    anchor_exp = exp_a[5+:EXP_FP16] + exp_b[5+:EXP_FP16] - BIAS_FP16 - BIAS_FP16;
                    
                    // shift_amount_prod[0+:EXP_FP16] = exp_a[5+:EXP_FP16] + exp_b[5+:EXP_FP16] - exp_a[0+:EXP_FP16] - exp_b[0+:EXP_FP16];
                    // shift_amount_prod[EXP_FP16+:EXP_FP16] = 0;
                end
                for (int i = 0; i < 2; i++) begin
                    // may incur truncation
                    shift_amount_prod[(EXP_FP16+2)*i+:EXP_FP16+2] = anchor_exp + BIAS_FP16 + BIAS_FP16 - exp_a[5*i+:EXP_FP16] - exp_b[5*i+:EXP_FP16];
                    // as per figure in product aligner.sv
                    rshift_stop_prod[i] = $signed( shift_amount_prod[(EXP_FP16+2)*i+:EXP_FP16+2] ) >= (4 * MANT_FP16 + 4);
                end
            end

            (mode == MIXED_BF16_FP32): begin
                if (ab_exp[0] >= ab_exp[1]) begin
                    anchor_exp = exp_a[0+:EXP_BF16] + exp_b[0+:EXP_BF16] - BIAS_BF16 - BIAS_BF16;
                end else begin
                    anchor_exp = exp_a[10+:EXP_BF16] + exp_b[10+:EXP_BF16] - BIAS_BF16 - BIAS_BF16;
                end
                for (int i = 0; i < 2; i++) begin
                    shift_amount_prod[(EXP_BF16+2)*i+:EXP_BF16+2] = anchor_exp + BIAS_BF16 + BIAS_BF16 - exp_a[10*i+:EXP_BF16] - exp_b[10*i+:EXP_BF16];
                    rshift_stop_prod[i] = $signed( shift_amount_prod[(EXP_BF16+2)*i+:EXP_BF16+2] ) >= (4 * MANT_BF16 + 4);
                end
            end

            (mode == MIXED_FP8_BF16 || mode == MIXED_FP8_FP16 || mode == MIXED_FP8_FP16): begin
                priority case (1'b1)
                    (ab_exp[0] >= ab_exp[1]) &&
                    (ab_exp[0] >= ab_exp[2]) &&
                    (ab_exp[0] >= ab_exp[3]) : begin
                        anchor_exp = exp_a[0+:EXP_FP8] + exp_b[0+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end

                    (ab_exp[1] >= ab_exp[0]) &&
                    (ab_exp[1] >= ab_exp[2]) &&
                    (ab_exp[1] >= ab_exp[3]) : begin
                        anchor_exp = exp_a[5+:EXP_FP8] + exp_b[5+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end

                    (ab_exp[2] >= ab_exp[0]) &&
                    (ab_exp[2] >= ab_exp[1]) &&
                    (ab_exp[2] >= ab_exp[2]) : begin
                        anchor_exp = exp_a[10+:EXP_FP8] + exp_b[10+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end

                    (exp_a[15+:EXP_FP8] + exp_b[15+:EXP_FP8] >= exp_a[0+:EXP_FP8] + exp_b[0+:EXP_FP8]) &&
                    (exp_a[15+:EXP_FP8] + exp_b[15+:EXP_FP8] >= exp_a[5+:EXP_FP8] + exp_b[5+:EXP_FP8]) &&
                    (exp_a[15+:EXP_FP8] + exp_b[15+:EXP_FP8] >= exp_a[10+:EXP_FP8] + exp_b[10+:EXP_FP8]) : begin
                        anchor_exp = exp_a[15+:EXP_FP8] + exp_b[15+:EXP_FP8] - BIAS_FP8 - BIAS_FP8;
                    end
                endcase

                for (int i = 0; i < 4; i++) begin
                    shift_amount_prod[(EXP_FP8+2)*i+:EXP_FP8+2] = anchor_exp + BIAS_FP8 + BIAS_FP8 - exp_a[5*i+:EXP_FP8] - exp_b[5*i+:EXP_FP8];
                    rshift_stop_prod[i] = $signed( shift_amount_prod[(EXP_FP8+2)*i+:EXP_FP8+2] ) >= 24;     // as per figure in product aligner.sv
                end
            end

            (mode == MULTIPLE_FP8 || mode == MULTIPLE_FP16 || mode == MULTIPLE_BF16 || mode == MULTIPLE_FP32 || mode == MIXED_INT4 || mode == MIXED_INT8 ): begin
                shift_amount_prod = 28'dx;
                anchor_exp = 10'dx;
                rshift_stop_prod = 4'dx;
            end

        endcase
    end

endmodule
