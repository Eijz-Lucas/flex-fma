import fma_pkg::*;
module normalizer #(
    parameter DATA_LEN   = 3 * MANT_FP16 + 5,
    parameter LZC_WIDTH  = 5,
    parameter EXP_WIDTH  = EXP_FP16,
    parameter MANT_WIDTH = MANT_FP16,
    parameter SUBNORMAL  = 1
) (
    input logic [ DATA_LEN-1:0] data_in,
    input logic                 result_sign,
    input logic [LZC_WIDTH-1:0] lzc,
    input logic                 no_one,
    input logic                 a_nan,
    b_nan,
    c_nan,
    a_inf,
    b_inf,
    c_inf,
    a_sign,
    b_sign,
    c_sign,
    a_zero,
    b_zero,
    input logic                 round_mode,
    input logic [EXP_WIDTH+1:0] postalign_exp,
    input logic                 sticky_addend,
    sticky_prod,

    output logic [EXP_WIDTH+MANT_WIDTH:0] result
);

    localparam ZERO = 0;
    localparam EXP_LTE_LZA = 1;
    localparam EXP_GT_LZA = 2;
    localparam INVALID = 3;
    localparam INFINITY = 4;

    logic [2:0] norm_case;

    logic       sub;
    logic       invalid;
    always_comb begin
        sub = a_sign ^ b_sign ^ c_sign;
        invalid = a_nan | b_nan | c_nan | (a_zero & b_inf) | (b_zero & a_inf) | (sub & c_inf & (a_inf | b_inf));
    end

    logic [DATA_LEN-1:0] mant_sft;
    assign mant_sft = (norm_case == EXP_LTE_LZA) ? data_in << (postalign_exp - 'd1) : lzc;

    //rounding
    logic sticky_mant;
    logic guard_bit, round_bit, sticky_bit, round_to_odd;
    assign guard_bit = mant_sft[DATA_LEN-(MANT_WIDTH+2)];
    assign round_bit = mant_sft[DATA_LEN-(MANT_WIDTH+3)];
    assign sticky_mant = mant_sft[DATA_LEN-(MANT_WIDTH+4)];
    assign sticky_bit = sticky_mant | sticky_addend | sticky_prod;
    assign round_to_odd = guard_bit | round_bit | sticky_bit;

    always_comb begin
        priority case (1'b1)
            invalid: begin
                norm_case = INVALID;
            end
            (a_inf | b_inf | c_inf): begin
                norm_case = INFINITY;
            end
            no_one: begin
                norm_case = ZERO;
            end
            ((postalign_exp <= lzc) && (SUBNORMAL == 'd1)): begin
                norm_case = EXP_LTE_LZA;
            end
            default: begin
                norm_case = EXP_GT_LZA;
            end
        endcase
    end

    logic [MANT_WIDTH-1:0] mant_norm;
    logic [ EXP_WIDTH-1:0] exp_norm;
    logic                  sign_norm;

    always_comb begin
        unique case (norm_case)
            INVALID: begin
                sign_norm = c_sign;
                mant_norm = {(MANT_WIDTH) {1'b1}};
                exp_norm  = {(EXP_WIDTH) {1'b1}};
            end
            INFINITY: begin
                sign_norm = (c_inf) ? c_sign : (a_sign ^ b_sign);
                mant_norm = {(MANT_WIDTH) {1'b0}};
                exp_norm  = {(EXP_WIDTH) {1'b1}};
            end
            ZERO: begin
                sign_norm = c_sign;
                mant_norm = {(MANT_WIDTH) {1'b0}};
                exp_norm  = {(EXP_WIDTH) {1'b0}};
            end
            EXP_LTE_LZA: begin
                sign_norm = result_sign;
                mant_norm = mant_sft[DATA_LEN-2-:MANT_WIDTH];
                exp_norm  = {(EXP_WIDTH) {1'b0}};
            end
            EXP_GT_LZA: begin
                sign_norm = result_sign;
                mant_norm = mant_sft[DATA_LEN-2-:MANT_WIDTH];
                if ((postalign_exp - lzc) >= {(EXP_WIDTH) {1'b1}}) begin
                    mant_norm = {(MANT_WIDTH) {1'b0}};
                    exp_norm  = {(EXP_WIDTH) {1'b1}};
                end else begin
                    mant_norm = mant_sft[DATA_LEN-2-:MANT_WIDTH];
                    exp_norm  = postalign_exp - lzc;
                end
            end
            default: begin
                sign_norm = c_sign;
                mant_norm = 'd0;
                exp_norm  = 'd0;
            end
        endcase
    end

    always_comb begin
        if (round_mode == 'd1) begin
            result = {sign_norm, exp_norm, mant_norm[MANT_WIDTH-1:1], round_to_odd};
        end else begin
            result = {sign_norm, exp_norm, mant_norm};
        end
    end

endmodule
