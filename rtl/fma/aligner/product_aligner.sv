import fma_pkg::*;
module product_aligner (

    input logic [ 3:0] mode,
    input logic [43:0] mant_prod,
    input logic [19:0] shift_amount_prod,
    input logic [ 3:0] rshift_stop_prod,

    output logic [99:0] postalign_prod,
    output logic [ 3:0] sticky_prod
);
    /*
     M: width of addend's mantissa,  m: width of multipliers'/mulitplicands' mantissa, @ means carry in    
     --------------------------------------------------------------------------------------------------------------
                                     Multiplicants and Multipliers are FP8(E5M2)
     --------------------------------------------------------------------------------------------------------------
     mant_anchor:                  ##.##### 6 ####### 
     mant_prod1:                   |                                                                      ##.##### 6 #######
     mant_prod2:                   |                                                                      ##.##### 6 #######
     mant_prod3:                   |                                                                      ##.##### 6 #######
     mant_a_lshift:  #.## M+1 ###GRS                                                                      |
     mant_a_rshift:  |             |                                                                  GR@@#.## M+1 #########...#
     prod_sft_range  |             |<---------------------------------------- (2M+4) ----------------------------------------->|
     a_sft_range:    |<-------------------------------------- (3M+7) --------------------------------------------------------->| 

     --------------------------------------------------------------------------------------------------------------
                                     Multiplicants and Multipliers are FP16/BF16
     --------------------------------------------------------------------------------------------------------------
     mant_anchor:                      ##.######## (2m+2) ##########
     mant_prod:                        |                                                        ##.######## (2m+2) ##########
     mant_a_lshift:  #.### (M+1) ####GRS                                                        
     mant_a_rshift:  |                 |                                                     GR@#.######### (M+1) ############
     prod_sft_range: |                 |<------------------------------------ (2M+4) --------------------------------------->|
     a_sft_range:    |<-------------------------------------- (3M+6) ------------------------------------------------------->|
    */

    localparam SFT_WIDTH_PROD_FP8 = 5;
    localparam SFT_WIDTH_PROD_FP16 = 6;
    localparam SFT_WIDTH_PROD_BF16 = 6;

    localparam FP16_POSTALIGN = 2 * MANT_FP16 + 4;
    localparam BF16_POSTALIGN = 2 * MANT_BF16 + 4;
    localparam FP32_POSTALIGN = 2 * MANT_FP32 + 4;

    localparam FP8_PROD = 2 * MANT_FP8 + 2;  // 6
    localparam FP16_PROD = 2 * MANT_FP16 + 2;  // 22
    localparam BF16_PROD = 2 * MANT_BF16 + 2;  // 16

    logic [ 2:0] dont_sft;
    logic [43:0] shift_out;

    always_comb begin
        dont_sft = 'd0;
        if (mode inside {MIXED_FP8_FP16, MIXED_FP8_BF16}) begin
            for (int i = 0; i < 4; i++) begin
                if (shift_amount_prod[i*SFT_WIDTH_PROD_FP8+:SFT_WIDTH_PROD_FP8] == 'd0) begin
                    dont_sft = i;
                end
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                if (shift_amount_prod[i*SFT_WIDTH_PROD_FP16+:SFT_WIDTH_PROD_FP16] == 'd0) begin
                    dont_sft[0] = i;
                end
            end
        end
    end

    always_comb begin
        postalign_prod = 'd0;
        shift_out = 'd0;

        unique case (1'b1)
            (mode == MIXED_FP8_FP16): begin
                for (int i = 0; i < 4; i++) begin
                    if (dont_sft == i) begin
                        {postalign_prod[i*FP16_POSTALIGN +: FP16_POSTALIGN], shift_out[i*FP8_PROD +: FP8_PROD]} = {
                            mant_prod[i*FP8_PROD+:FP8_PROD], {(FP16_POSTALIGN) {1'b0}}
                        };
                    end else if (rshift_stop_prod[i] == 0) begin
                        {postalign_prod[i*FP16_POSTALIGN +: FP16_POSTALIGN], shift_out[i*FP8_PROD +: FP8_PROD]} = {
                            {(FP16_POSTALIGN) {1'b0}}, mant_prod[i*FP8_PROD+:FP8_PROD]
                        };
                    end else begin
                        {postalign_prod[i*FP16_POSTALIGN +: FP16_POSTALIGN], shift_out[i*FP8_PROD +: FP8_PROD]} = {mant_prod[i*FP8_PROD +: FP8_PROD], {(FP16_POSTALIGN-FP8_PROD){1'b0}}, {(FP8_PROD){1'b0}}} >> shift_amount_prod[i*SFT_WIDTH_PROD_FP8 +: SFT_WIDTH_PROD_FP8];
                    end
                end
            end
            (mode == MIXED_FP8_BF16): begin
                for (int i = 0; i < 4; i++) begin
                    if (dont_sft == i) begin
                        {postalign_prod[i*BF16_POSTALIGN +: BF16_POSTALIGN], shift_out[i*FP8_PROD +: FP8_PROD]} = {
                            mant_prod[i*FP8_PROD+:FP8_PROD], {(BF16_POSTALIGN) {1'b0}}
                        };
                    end else if (rshift_stop_prod[i] == 0) begin
                        {postalign_prod[i*BF16_POSTALIGN +: BF16_POSTALIGN], shift_out[i*FP8_PROD +: FP8_PROD]} = {
                            {(BF16_POSTALIGN) {1'b0}}, mant_prod[i*FP8_PROD+:FP8_PROD]
                        };
                    end else begin
                        {postalign_prod[i*BF16_POSTALIGN +: BF16_POSTALIGN], shift_out[i*FP8_PROD +: FP8_PROD]} = {mant_prod[i*FP8_PROD +: FP8_PROD], {(BF16_POSTALIGN-FP8_PROD){1'b0}}, {(FP8_PROD){1'b0}}} >> shift_amount_prod[i*SFT_WIDTH_PROD_FP8 +: SFT_WIDTH_PROD_FP8];
                    end
                end
            end
            (mode == MIXED_FP16_FP32): begin
                for (int i = 0; i < 2; i++) begin
                    if (dont_sft == i) begin
                        {postalign_prod[i*FP32_POSTALIGN +: FP32_POSTALIGN], shift_out[i*FP16_PORD +: FP16_PROD]} = {
                            mant_prod[i*FP16_PROD+:FP16_PROD], {(FP32_POSTALIGN) {1'b0}}
                        };
                    end else if (rshift_stop_prod[i] == 0) begin
                        {postalign_prod[i*FP32_POSTALIGN +: FP32_POSTALIGN], shift_out[i*FP16_PORD +: FP16_PROD]} = {
                            {(FP32_POSTALIGN) {1'b0}}, mant_prod[i*FP16_PROD+:FP16_PROD]
                        };
                    end else begin
                        {postalign_prod[i*FP32_POSTALIGN +: FP32_POSTALIGN], shift_out[i*FP16_PORD +: FP16_PROD]} = {mant_prod[i*FP16_PROD +: FP16_PROD], {(FP32_POSTALIGN-FP16_PROD){1'b0}}, {(FP16_PROD){1'b0}}} >> shift_amount_prod[i*SFT_WIDTH_PROD_FP16 +: SFT_WIDTH_PROD_FP16];
                    end
                end
            end
            (mode == MIXED_BF16_FP32): begin
                for (int i = 0; i < 2; i++) begin
                    if (dont_sft == i) begin
                        {postalign_prod[i*FP32_POSTALIGN +: FP32_POSTALIGN], shift_out[i*BF16_PROD +: BF16_PROD]} = {
                            mant_prod[i*BF16_PROD+:BF16_PROD], {(FP32_POSTALIGN) {1'b0}}
                        };
                    end else if (rshift_stop_prod[i] == 0) begin
                        {postalign_prod[i*FP32_POSTALIGN +: FP32_POSTALIGN], shift_out[i*BF16_PROD +: BF16_PROD]} = {
                            {(FP32_POSTALIGN) {1'b0}}, mant_prod[i*BF16_PROD+:BF16_PROD]
                        };
                    end else begin
                        {postalign_prod[i*FP32_POSTALIGN +: FP32_POSTALIGN], shift_out[i*BF16_PROD +: BF16_PROD]} = {mant_prod[i*BF16_PROD +: BF16_PROD], {(FP32_POSTALIGN-BF16_PROD){1'b0}}, {(BF16_PROD){1'b0}}} >> shift_amount_prod[i*SFT_WIDTH_PROD_BF16 +: SFT_WIDTH_PROD_BF16];
                    end
                end
            end
            default: begin
                postalign_prod = 'dx;
                shift_out = 'dx;
            end
        endcase
    end

    always_comb begin
        unique case (mode)
            MIXED_FP8_FP16, MIXED_FP8_BF16: begin
                for (int i = 0; i < 4; i++) begin
                    sticky_prod[i] = |shift_out[i*FP8_PROD+:FP8_PROD];
                end
            end
            MIXED_FP16_FP32: begin
                for (int i = 0; i < 2; i++) begin
                    sticky_prod[i] = |shift_out[i*FP16_PROD+:FP16_PROD];
                end
            end
            MIXED_BF16_FP32: begin
                for (int i = 0; i < 2; i++) begin
                    sticky_prod[i] = |shift_out[i*BF16_PROD+:BF16_PROD];
                end
            end
        endcase
    end

endmodule
