// Only for mixed mode

module product_aligner import fpu_pkg::*; (             // align_finalizer
    
    input logic             mix,
    input logic [2:0]       c_dtype,
    input logic [2:0]       ab_dtype,
    input logic [43:0]      mant_prod_sum,              // 2m+2, note that ununsed bits must be padded with 0
    input logic [19:0]      shift_amount_prod,          // e+2, always positive (since its relative to anchor)
    input logic [1:0]       rshift_stop_prod,           // shift right exceed
    
    output logic [87:0]     postalign_prod_sum          // as shown in the figure below

);

    // M: width of addend's mantissa,  m: width of multipliers'/mulitplicands' mantissa
    
    // --------------------------------------------------------------------------------------------------------------
    //                                 Multiplicants and Multipliers are FP8(E5M2)
    // --------------------------------------------------------------------------------------------------------------
    // mant_anchor:                  ##.##### 6 #######                                                                     (2m+2=6)
    // mant_prod1:                   |                 ##.##### 6 #######
    // mant_prod2:                   |                                   ##.##### 6 #######
    // mant_prod3:                   |                                                     ##.##### 6 #######
    // prod_sft_range:               |<------------------------------- 24 --------------------------------->|               (8m+8=24)
    // mant_a_lshift:  #.## M+1 ###GGS                                                                      |
    // mant_a_rshift:  |                                                                                    #.## M+1 ### 
    // a_sft_range:    |<------------------------------------- (27+M) ------------------------------------->|               (M=10 or M=7 or M=23)
    
    
    // --------------------------------------------------------------------------------------------------------------
    //                                 Multiplicants and Multipliers are FP16/BF16
    // --------------------------------------------------------------------------------------------------------------
    // mant_anchor:                      ##.######## (2m+2) ##########
    // mant_prod:                        |                            ##.######## (2m+2) ##########
    // prod_sft_range:                   |<---------------------- (4m+4) ------------------------>|                         (m=10 or m=7)
    // mant_a_lshift:  #.### (M+1) ####GGS                                                        |                         (M=23)
    // mant_a_rshift:  |                                                                          #.### (M+1) ####
    // a_sft_range:    |<------------------------------ (4m+M+7) -------------------------------->|

    
    // width of the product before/after alignment, as shown in the figure above
    localparam FP8_PROD = 2*MANT_FP8+2;         // 6
    localparam FP16_PROD = 2*MANT_FP16+2;       // 22
    localparam BF16_PROD = 2*MANT_BF16+2;       // 16
    localparam FP8_POSTALIGN = 4*FP8_PROD;      // 24
    localparam FP16_POSTALIGN = 2*FP16_PROD;    // 44
    localparam BF16_POSTALIGN = 2*BF16_PROD;    // 32
    
    
    logic [43:0] shiftout_sum;          // 2m+2
    logic        ext_bit;               // temporary variable
    logic [43:0] ext_mask;              // temporary variable

    always_comb begin
        postalign_prod_sum = 88'b0;
        shiftout_sum = 44'b0;               // unused bits are padded with 0

        unique case (1'b1)
            (mix && ab_dtype == FP16): begin
                for (int i = 0; i < 2; i++) begin
                    {postalign_prod_sum[FP16_POSTALIGN*i+:FP16_POSTALIGN], shiftout_sum[FP16_PROD*i+:FP16_PROD]} = rshift_stop_prod[i]?
                        {FP16_POSTALIGN+FP16_PROD{1'b0}} :
                        {mant_prod_sum[FP16_PROD*i+:FP16_PROD], {FP16_POSTALIGN{1'b0}}} >> shift_amount_prod[(EXP_FP16+2)*i+:EXP_FP16+2];
                end
            end

            (mix && ab_dtype == BF16): begin
                for (int i = 0; i < 2; i++) begin
                    {postalign_prod_sum[BF16_POSTALIGN*i+:BF16_POSTALIGN], shiftout_sum[BF16_PROD*i+:BF16_PROD]} = rshift_stop_prod[i]?
                        {BF16_POSTALIGN+BF16_PROD{1'b0}} :
                        {mant_prod_sum[BF16_PROD*i+:BF16_PROD], {BF16_POSTALIGN{1'b0}}} >> shift_amount_prod[(EXP_BF16+2)*i+:EXP_BF16+2];
                end
            end

            ( !mix || (mix && c_dtype == INT32) ): begin
                postalign_prod_sum = 88'dx;
            end

        endcase
    end


endmodule
