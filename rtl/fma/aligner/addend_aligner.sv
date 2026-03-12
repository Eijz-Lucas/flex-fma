module addend_aligner import fpu_pkg::*; (
    input logic [3:0]       mode,
    input logic             mix,
    input logic [2:0]       c_dtype,
    input logic [2:0]       ab_dtype,
    input logic [31:0]      mant_a,                     // m+1
    input logic [27:0]      shift_amount_a,             // e+2
    input logic [3:0]       lshift_stop_a,              // shift left exceed
    input logic [3:0]       rshift_stop_a,              // shift right exceed
    
    output logic [73:0]     postalign_mant_a,           // 3m+5
    output logic [3:0]      sticky_shift_out            // sticky bit
);

    `UNUSED_VAR(mix)
    `UNUSED_VAR(c_dtype)

    logic [23:0] shift_out;                             // m+1, temporary variable
    logic rshift_stop_a_tmp;

    always_comb begin
        postalign_mant_a = 74'b0;
        sticky_shift_out = 4'b0;

        unique case (1'b1)
            (mode == MULTIPLE_FP32): begin
                {postalign_mant_a[3*MANT_FP32+4:0], shift_out[MANT_FP32:0]} = rshift_stop_a[0] ? 0 :
                    { mant_a[MANT_FP32:0], {(3*MANT_FP32+5){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[MANT_FP32:0]);
                
                sticky_shift_out[0] = rshift_stop_a[0]? (|mant_a[MANT_FP32:0]) : (|shift_out[MANT_FP32:0]);
            end

            (mode == MULTIPLE_FP16): begin
                for (int i = 0; i < 2; i++) begin
                    {postalign_mant_a[(3*MANT_FP16+5)*i+:3*MANT_FP16+5], shift_out[MANT_FP16:0]} = rshift_stop_a[i] ? 0 :
                        { mant_a[16*i+:MANT_FP16+1], {(3*MANT_FP16+5){1'b0}} } >> ((lshift_stop_a[i])? 0 : shift_amount_a[(EXP_FP16+2)*i+:EXP_FP16+2]);
                    
                    sticky_shift_out[i] = rshift_stop_a[i]? (|mant_a[16*i+:MANT_FP16+1]) : (|shift_out[MANT_FP16:0]);
                end
            end

            (mode == MULTIPLE_BF16): begin
                for (int i = 0; i < 2; i++) begin
                    {postalign_mant_a[(3*MANT_BF16+5)*i+:3*MANT_BF16+5], shift_out[MANT_BF16:0]} = rshift_stop_a[i] ? 0 :
                        { mant_a[16*i+:MANT_BF16+1], {(3*MANT_BF16+5){1'b0}} } >> ((lshift_stop_a[i])? 0 : shift_amount_a[(EXP_BF16+2)*i+:EXP_BF16+2]);
                    
                    sticky_shift_out[i] = rshift_stop_a[i]? (|mant_a[8*i+:MANT_BF16+1]) : (|shift_out[MANT_BF16:0]);
                end
            end

            (mode == MULTIPLE_FP8): begin
                for (int i = 0; i < 4; i++) begin
                    {postalign_mant_a[(3*MANT_FP8+5)*i+:3*MANT_FP8+5], shift_out[MANT_FP8:0]} = rshift_stop_a[i] ? 0 :
                        { mant_a[8*i+:MANT_FP8+1], {(3*MANT_FP8+5){1'b0}} } >> ((lshift_stop_a[i])? 0 : shift_amount_a[(EXP_FP8+2)*i+:EXP_FP8+2]);
                    
                    sticky_shift_out[i] = rshift_stop_a[i]? (|mant_a[8*i+:MANT_FP8+1]) : (|shift_out[MANT_FP8:0]);
                end
            end

            (mode == MIXED_FP16_FP32 || mode == MIXED_BF16_FP32 || mode == MIXED_FP8_FP32): begin
                
                // as per figure in product_aligner.sv
                
                /* verilator lint_off CASEINCOMPLETE */
                unique case (ab_dtype)
                    FP16: begin
                        rshift_stop_a_tmp = ( $signed(shift_amount_a[EXP_FP32+1:0]) >= ( 4*MANT_FP16 + MANT_FP32+7 ) );  // 4m+M+7, as per figure in product_aligner.sv
                        {postalign_mant_a[4*MANT_FP16+MANT_FP32+6:0], shift_out[MANT_FP32:0]} = rshift_stop_a_tmp ? 0 :
                            { mant_a[MANT_FP32:0], {(4*MANT_FP16+MANT_FP32+7){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[EXP_FP32+1:0]);
                    end
                        
                    BF16: begin
                        rshift_stop_a_tmp = ( $signed(shift_amount_a[EXP_FP32+1:0]) >= ( 4*MANT_BF16 + MANT_FP32+7 ) );
                        {postalign_mant_a[4*MANT_BF16+MANT_FP32+6:0], shift_out[MANT_FP32:0]} = rshift_stop_a_tmp ? 0 :
                            { mant_a[MANT_FP32:0], {(4*MANT_BF16+MANT_FP32+7){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[EXP_FP32+1:0]);
                    end
                    
                    FP8: begin
                        rshift_stop_a_tmp = ( $signed(shift_amount_a[EXP_FP32+1:0]) >= ( 27 + MANT_FP32 ) );    // 27+M, as per figure in product_aligner.sv
                        {postalign_mant_a[26+MANT_FP32:0], shift_out[MANT_FP32:0]} = rshift_stop_a_tmp ? 0 :
                            { mant_a[MANT_FP32:0], {(27+MANT_FP32){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[EXP_FP32+1:0]);
                    end
                endcase
                /* verilator lint_on CASEINCOMPLETE */

                sticky_shift_out[0] = rshift_stop_a_tmp? (|mant_a[MANT_FP32:0]) : (|shift_out[MANT_FP32:0]);
            end

            (mode == MIXED_FP8_FP16): begin
                
                rshift_stop_a_tmp = ( $signed(shift_amount_a[EXP_FP16+1:0]) >= (27 + MANT_FP16) );   // 27+M, as per figure in product_aligner.sv
                
                {postalign_mant_a[26+MANT_FP16:0], shift_out[MANT_FP16:0]} = rshift_stop_a_tmp ? 0 :
                    { mant_a[MANT_FP16:0], {(27+MANT_FP16){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[EXP_FP16+1:0]);
                
                sticky_shift_out[0] = rshift_stop_a_tmp? (|mant_a[MANT_FP16:0]) : (|shift_out[MANT_FP16:0]);
            end

            (mode == MIXED_FP8_BF16): begin
                rshift_stop_a_tmp = ( $signed(shift_amount_a[EXP_BF16+1:0]) >= (27 + MANT_BF16) );   // 27+M, as per figure in product_aligner.sv

                {postalign_mant_a[26+MANT_BF16:0], shift_out[MANT_BF16:0]} = rshift_stop_a_tmp ? 0 :
                    { mant_a[MANT_BF16:0], {(27+MANT_BF16){1'b0}} } >> ((lshift_stop_a[0])? 0 : shift_amount_a[EXP_BF16+1:0]);
                
                sticky_shift_out[0] = rshift_stop_a_tmp? (|mant_a[MANT_BF16:0]) : (|shift_out[MANT_BF16:0]);
            end

            (mode == MIXED_INT4 || mode == MIXED_INT8): begin
                postalign_mant_a = {42'd0, mant_a};
                sticky_shift_out = 4'dx;
            end

        endcase
    end

endmodule
