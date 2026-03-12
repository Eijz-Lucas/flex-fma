module normalizer
    import fpu_pkg::*;
(
    input logic        mix,
    input logic [ 2:0] ab_dtype,
    input logic [ 2:0] c_dtype,
    input logic [ 1:0] round_mode,
    input logic [73:0] result_in,
    input logic [ 3:0] result_sign,
    input logic [19:0] lza,                    //fp8:5, fp16:6, bf16:6, fp32:7
    input logic [ 3:0] no_one,
    input logic [ 3:0] a_nan,
    input logic [ 3:0] b_nan,
    input logic [ 3:0] c_nan,
    input logic [ 3:0] a_inf,
    input logic [ 3:0] b_inf,
    input logic [ 3:0] c_inf,
    input logic [ 3:0] a_sign,
    input logic [ 3:0] b_sign,
    input logic [ 3:0] c_sign,
    input logic [ 3:0] a_zero,
    input logic [ 3:0] b_zero,
    input logic [27:0] postalign_exp,
    // input logic [ 3:0] lshift_stop_addend,
    input logic [ 3:0] sticky_sft_out_addend,
    input logic        sticky_sft_out_prod,
    input logic        int_overflow_p,
    input logic        int_overflow_n,

    output logic [31:0] result,
    output logic [ 3:0] overflow,
    output logic [ 3:0] underflow,
    output logic [ 3:0] inexact,
    output logic [ 3:0] invalid
);

    localparam ZERO = 0;  //mantissa is zero
    localparam EXP_LTE_ZERO = 1;  //exp less than or equal zero
    localparam EXP_LTE_LZA = 2;  //exp less than or equal lza
    localparam EXP_GT_LZA = 3;  //exp greater than lza
    localparam INVALID = 4;  //exception
    localparam INFINITY = 5;  //infinity

    logic          [ 2:0] normalize_case                       [0:3];
    logic          [ 1:0] seg_num;
    logic signed   [ 9:0] exp_seg_1;  //e+2
    logic signed   [ 9:0] exp_seg_2                            [0:1];
    logic signed   [ 6:0] exp_seg_4                            [0:3];
    logic          [73:0] mant_seg_1;  //3m+5
    logic          [34:0] mant_seg_2                           [0:1];
    logic          [10:0] mant_seg_4                           [0:3];
    logic unsigned [ 6:0] lza_seg_1;
    logic unsigned [ 5:0] lza_seg_2                            [0:1];
    logic unsigned [ 4:0] lza_seg_4                            [0:3];
    logic          [ 3:0] sub;  //c and a*b have different sign

    always_comb begin
        if (seg_num == 'd1) begin
            exp_seg_1 = postalign_exp[9:0];
            if (~mix) begin
                mant_seg_1 = result_in;
            end else begin
                case (c_dtype)
                    FP16: begin
                        mant_seg_1 = {result_in[36:0], 37'd0};  //27+M
                    end
                    BF16: begin
                        mant_seg_1 = {result_in[33:0], 40'd0};
                    end
                    FP32: begin
                        case (ab_dtype)
                            FP16: begin
                                mant_seg_1 = {result_in[69:0], 4'd0};  //4m+M+7
                            end
                            BF16: begin
                                mant_seg_1 = {result_in[57:0], 16'd0};
                            end
                            FP8: begin
                                mant_seg_1 = {result_in[49:0], 24'd0};  //27+M
                            end
                            default: mant_seg_1 = 'dx;
                        endcase
                    end
                    default: mant_seg_1 = 'dx;
                endcase
            end
            lza_seg_1 = lza[6:0];
        end else begin
            exp_seg_1  = 'dx;
            mant_seg_1 = 'dx;
            lza_seg_1  = 'dx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                lza_seg_2[i] = lza[10*i+:6];
                if (c_dtype == FP16) begin
                    exp_seg_2[i]  = {{3{postalign_exp[7*i+6]}}, postalign_exp[7*i+:7]};
                    mant_seg_2[i] = result_in[38*i+:35];
                end else begin
                    exp_seg_2[i]  = postalign_exp[10*i+:10];
                    mant_seg_2[i] = {result_in[38*i+:26], 9'd0};
                end
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                lza_seg_2[i]  = 6'dx;
                exp_seg_2[i]  = 10'dx;
                mant_seg_2[i] = 35'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                lza_seg_4[i]  = lza[5*i+:5];
                exp_seg_4[i]  = postalign_exp[7*i+:7];
                mant_seg_4[i] = result_in[19*i+:11];
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                lza_seg_4[i]  = 'dx;
                exp_seg_4[i]  = 'dx;
                mant_seg_4[i] = 'dx;
            end
        end
    end

    always_comb begin
        if (mix || c_dtype == FP32) begin
            seg_num = 2'd1;
        end else begin
            if (c_dtype == FP8) begin
                seg_num = 2'd3;
            end else begin
                seg_num = 2'd2;
            end
        end
    end

    always_comb begin
        for (int i = 0; i < 4; i++) begin
            sub[i] = a_sign[i] ^ b_sign[i] ^ c_sign[i];
            invalid[i] = a_nan[i] | b_nan[i] | c_nan[i] | (a_zero[i]&&b_inf[i]) | (b_zero[i]&&a_inf[i]) | (sub[i] && c_inf[i] && (a_inf[i] | b_inf[i]));
        end
    end

    always_comb begin
        for (int i = 0; i < 4; i++) begin
            normalize_case[i] = 'd0;
        end
        case (seg_num)
            2'd1: begin
                if (invalid[0]) begin
                    normalize_case[0] = INVALID;
                end else if (a_inf[0] | b_inf[0] | c_inf[0]) begin
                    normalize_case[0] = INFINITY;
                end else if (no_one[0] == 'b1) begin
                    normalize_case[0] = ZERO;
                end else if (exp_seg_1 <= 'd0) begin
                    normalize_case[0] = EXP_LTE_ZERO;
                end else if (exp_seg_1 <= lza_seg_1) begin
                    normalize_case[0] = EXP_LTE_LZA;
                end else begin
                    normalize_case[0] = EXP_GT_LZA;
                end
            end
            2'd2: begin
                for (int i = 0; i < 2; i++) begin
                    if (invalid[i]) begin
                        normalize_case[i] = INVALID;
                    end else if (a_inf[i] | b_inf[i] | c_inf[i]) begin
                        normalize_case[i] = INFINITY;
                    end else if (no_one[i] == 'b1) begin
                        normalize_case[i] = ZERO;
                    end else if (exp_seg_2[i] <= 'd0) begin
                        normalize_case[i] = EXP_LTE_ZERO;
                    end else if (exp_seg_2[i] <= lza_seg_2[i]) begin
                        normalize_case[i] = EXP_LTE_LZA;
                    end else begin
                        normalize_case[i] = EXP_GT_LZA;
                    end
                end
            end
            2'd3: begin
                for (int i = 0; i < 4; i++) begin
                    if (invalid[i]) begin
                        normalize_case[i] = INVALID;
                    end else if (a_inf[i] | b_inf[i] | c_inf[i]) begin
                        normalize_case[i] = INFINITY;
                    end else if (no_one[i] == 'b1) begin
                        normalize_case[i] = ZERO;
                    end else if (exp_seg_4[i] <= 'd0) begin
                        normalize_case[i] = EXP_LTE_ZERO;
                    end else if (exp_seg_4[i] <= lza_seg_4[i]) begin
                        normalize_case[i] = EXP_LTE_LZA;
                    end else begin
                        normalize_case[i] = EXP_GT_LZA;
                    end
                end
            end
            default: begin
                for (int i = 0; i < 4; i++) begin
                    normalize_case[i] = 'dx;
                end
            end
        endcase
    end

    //right shift amount, max value is m+2(2bit for guard bit and round bit)
    /*
    when right shift amount is max value
    --------------------------------------------------------------------
    before right shift      *.******************************
    after right shift       0.00*****00GR***********sticky**************
                                      (00)                 |-shift out-|
                            |---(m+2)---|                 
                            |------------(3m+5)------------|---(m+2)---|
    --------------------------------------------------------------------
    */
    logic unsigned [4:0] r_sft_amt_seg_1;  //log2(23+2) 
    logic unsigned [3:0] r_sft_amt_seg_2                [0:1];  //log2(10+2)
    logic unsigned [2:0] r_sft_amt_seg_4                [0:3];  //log2(2+2)
    localparam R_SFT_MAX_SEG_1 = 25;
    localparam R_SFT_MAX_SEG_2 = 12;
    localparam R_SFT_MAX_SEG_4 = 4;
    //left shift amount, equal to lza or exp-1
    logic unsigned [9:0] l_sft_amt_seg_1;
    logic unsigned [9:0] l_sft_amt_seg_2 [0:1];
    logic unsigned [6:0] l_sft_amt_seg_4 [0:3];

    always_comb begin
        if (seg_num == 2'd1) begin
            if (normalize_case[0] == EXP_LTE_ZERO) begin
                r_sft_amt_seg_1 = 'd1 - exp_seg_1;
                if (r_sft_amt_seg_1 > R_SFT_MAX_SEG_1) begin
                    r_sft_amt_seg_1 = R_SFT_MAX_SEG_1;
                end
            end else begin
                r_sft_amt_seg_1 = 'dx;
            end
        end else begin
            r_sft_amt_seg_1 = 'dx;
        end
    end

    always_comb begin
        if (seg_num == 2'd2) begin
            for (int i = 0; i < 2; i++) begin
                if (normalize_case[i] == EXP_LTE_ZERO) begin
                    r_sft_amt_seg_2[i] = 'd1 - exp_seg_2[i];
                    if (r_sft_amt_seg_2[i] > R_SFT_MAX_SEG_2) begin
                        r_sft_amt_seg_2[i] = R_SFT_MAX_SEG_2;
                    end
                end else begin
                    r_sft_amt_seg_2[i] = 'dx;
                end
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                r_sft_amt_seg_2[i] = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 2'd3) begin
            for (int i = 0; i < 4; i++) begin
                if (normalize_case[i] == EXP_LTE_ZERO) begin
                    r_sft_amt_seg_4[i] = 'd1 - exp_seg_4[i];
                    if (r_sft_amt_seg_4[i] > R_SFT_MAX_SEG_4) begin
                        r_sft_amt_seg_4[i] = R_SFT_MAX_SEG_4;
                    end
                end else begin
                    r_sft_amt_seg_4[i] = 'dx;
                end
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                r_sft_amt_seg_4[i] = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd1) begin
            case (normalize_case[0])
                EXP_LTE_LZA: begin
                    l_sft_amt_seg_1 = exp_seg_1 - 'd1;
                end
                EXP_GT_LZA: begin
                    l_sft_amt_seg_1 = lza_seg_1;
                end
                default: begin
                    l_sft_amt_seg_1 = 'dx;
                end
            endcase
        end else begin
            l_sft_amt_seg_1 = 'dx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                case (normalize_case[i])
                    EXP_LTE_LZA: begin
                        l_sft_amt_seg_2[i] = exp_seg_2[i] - 'd1;
                    end
                    EXP_GT_LZA: begin
                        l_sft_amt_seg_2[i] = lza_seg_2[i];
                    end
                    default: begin
                        l_sft_amt_seg_2[i] = 'dx;
                    end
                endcase
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                l_sft_amt_seg_2[i] = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                case (normalize_case[i])
                    EXP_LTE_LZA: begin
                        l_sft_amt_seg_4[i] = exp_seg_4[i] - 'd1;
                    end
                    EXP_GT_LZA: begin
                        l_sft_amt_seg_4[i] = lza_seg_4[i];
                    end
                    default: begin
                        l_sft_amt_seg_4[i] = 'dx;
                    end
                endcase
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                l_sft_amt_seg_4[i] = 'dx;
            end
        end
    end

    logic [24:0] r_sft_out_seg_1;  //m+2, used for generate sticky bit
    logic [11:0] r_sft_out_seg_2                                                        [0:1];
    logic [ 3:0] r_sft_out_seg_4                                                        [0:3];
    logic [74:0] mant_extended_seg_1;  //3m+5+1, 1 bit used for judge lza correct or not
    logic [35:0] mant_extended_seg_2                                                    [0:1];
    logic [11:0] mant_extended_seg_4                                                    [0:3];
    logic        guard_bit_seg_1;
    logic        round_bit_seg_1;
    logic        sticky_bit_seg_1;
    logic [ 1:0] guard_bit_seg_2;
    logic [ 1:0] round_bit_seg_2;
    logic [ 1:0] sticky_bit_seg_2;
    logic [ 3:0] round_bit_seg_4;
    logic [ 3:0] guard_bit_seg_4;
    logic [ 3:0] sticky_bit_seg_4;
    logic        anticipate_right_seg_1;  //1:anticipate right; 0:anticipate wrong
    logic [ 1:0] anticipate_right_seg_2;
    logic [ 3:0] anticipate_right_seg_4;

    always_comb begin
        if (seg_num == 'd1) begin
            case (normalize_case[0])
                EXP_LTE_ZERO: begin
                    {mant_extended_seg_1, r_sft_out_seg_1} = {1'd0, mant_seg_1, 25'd0} >> r_sft_amt_seg_1;
                end
                EXP_LTE_LZA, EXP_GT_LZA: begin
                    {mant_extended_seg_1, r_sft_out_seg_1} = {
                        ({1'd0, mant_seg_1} << l_sft_amt_seg_1), 25'd0
                    };
                end
                default: begin
                    {mant_extended_seg_1, r_sft_out_seg_1} = 'dx;
                end
            endcase
        end else begin
            {mant_extended_seg_1, r_sft_out_seg_1} = 'dx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                case (normalize_case[i])
                    EXP_LTE_ZERO: begin
                        {mant_extended_seg_2[i], r_sft_out_seg_2[i]} = {1'd0, mant_seg_2[i], 12'd0} >> r_sft_amt_seg_2[i];
                    end
                    EXP_LTE_LZA, EXP_GT_LZA: begin
                        {mant_extended_seg_2[i], r_sft_out_seg_2[i]} = {
                            ({1'd0, mant_seg_2[i]} << l_sft_amt_seg_2[i]), 12'd0
                        };
                    end
                    default: begin
                        {mant_extended_seg_2[i], r_sft_out_seg_2[i]} = 'dx;
                    end
                endcase
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                {mant_extended_seg_2[i], r_sft_out_seg_2[i]} = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                case (normalize_case[i])
                    EXP_LTE_ZERO: begin
                        {mant_extended_seg_4[i], r_sft_out_seg_4[i]} = {1'd0, mant_seg_4[i], 4'd0} >> r_sft_amt_seg_4[i];
                    end
                    EXP_LTE_LZA, EXP_GT_LZA: begin
                        {mant_extended_seg_4[i], r_sft_out_seg_4[i]} = {
                            ({1'd0, mant_seg_4[i]} << l_sft_amt_seg_4[i]), 4'd0
                        };
                    end
                    default: begin
                        {mant_extended_seg_4[i], r_sft_out_seg_4[i]} = 'dx;
                    end
                endcase
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                {mant_extended_seg_4[i], r_sft_out_seg_4[i]} = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd1) begin
            if (~mant_extended_seg_1[74]) begin
                anticipate_right_seg_1 = 'b1;
            end else begin
                anticipate_right_seg_1 = 'b0;
            end
        end else begin
            anticipate_right_seg_1 = 'bx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                if (~mant_extended_seg_2[i][35]) begin
                    anticipate_right_seg_2[i] = 'b1;
                end else begin
                    anticipate_right_seg_2[i] = 'b0;
                end
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                anticipate_right_seg_2[i] = 'bx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                if (~mant_extended_seg_4[i][11]) begin
                    anticipate_right_seg_4[i] = 'b1;
                end else begin
                    anticipate_right_seg_4[i] = 'b0;
                end
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                anticipate_right_seg_4[i] = 'bx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd1) begin
            case (c_dtype)
                FP16: begin
                    guard_bit_seg_1  = mant_extended_seg_1[74-MANT_FP16-2];
                    round_bit_seg_1  = mant_extended_seg_1[74-MANT_FP16-3];
                    sticky_bit_seg_1 = |{mant_extended_seg_1[74-MANT_FP16-4:0], r_sft_out_seg_1};
                    if ((normalize_case[0] == EXP_GT_LZA) && (~anticipate_right_seg_1)) begin
                        guard_bit_seg_1 = mant_extended_seg_1[74-MANT_FP16-1];
                        round_bit_seg_1 = mant_extended_seg_1[74-MANT_FP16-2];
                        sticky_bit_seg_1 = |{mant_extended_seg_1[74-MANT_FP16-3:0], r_sft_out_seg_1};
                    end
                end
                BF16: begin
                    guard_bit_seg_1  = mant_extended_seg_1[74-MANT_BF16-2];
                    round_bit_seg_1  = mant_extended_seg_1[74-MANT_BF16-3];
                    sticky_bit_seg_1 = |{mant_extended_seg_1[74-MANT_BF16-4:0], r_sft_out_seg_1};
                    if ((normalize_case[0] == EXP_GT_LZA) && (~anticipate_right_seg_1)) begin
                        guard_bit_seg_1 = mant_extended_seg_1[74-MANT_BF16-1];
                        round_bit_seg_1 = mant_extended_seg_1[74-MANT_BF16-2];
                        sticky_bit_seg_1 = |{mant_extended_seg_1[74-MANT_BF16-3:0], r_sft_out_seg_1};
                    end
                end
                FP32: begin
                    guard_bit_seg_1  = mant_extended_seg_1[74-MANT_FP32-2];
                    round_bit_seg_1  = mant_extended_seg_1[74-MANT_FP32-3];
                    sticky_bit_seg_1 = |{mant_extended_seg_1[74-MANT_FP32-4:0], r_sft_out_seg_1};
                    if ((normalize_case[0] == EXP_GT_LZA) && (~anticipate_right_seg_1)) begin
                        guard_bit_seg_1 = mant_extended_seg_1[74-MANT_FP32-1];
                        round_bit_seg_1 = mant_extended_seg_1[74-MANT_FP32-2];
                        sticky_bit_seg_1 = |{mant_extended_seg_1[74-MANT_FP32-3:0], r_sft_out_seg_1};
                    end
                end
                default: begin
                    guard_bit_seg_1  = 'dx;
                    round_bit_seg_1  = 'dx;
                    sticky_bit_seg_1 = 'dx;
                end
            endcase
            sticky_bit_seg_1 = sticky_bit_seg_1 | sticky_sft_out_addend[0] | sticky_sft_out_prod;
        end else begin
            guard_bit_seg_1  = 'dx;
            round_bit_seg_1  = 'dx;
            sticky_bit_seg_1 = 'dx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                case (c_dtype)
                    FP16: begin
                        guard_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_FP16-2];
                        round_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_FP16-3];
                        sticky_bit_seg_2[i] = |{mant_extended_seg_2[i][35-MANT_FP16-4:0], r_sft_out_seg_2[i]};
                        if (normalize_case[i] == EXP_GT_LZA && (~anticipate_right_seg_2[i])) begin
                            guard_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_FP16-1];
                            round_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_FP16-2];
                            sticky_bit_seg_2[i] = |{mant_extended_seg_2[i][35-MANT_FP16-3:0], r_sft_out_seg_2[i]};
                        end
                    end
                    BF16: begin
                        guard_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_BF16-2];
                        round_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_BF16-3];
                        sticky_bit_seg_2[i] = |{mant_extended_seg_2[i][35-MANT_BF16-4:0], r_sft_out_seg_2[i]};
                        if (normalize_case[i] == EXP_GT_LZA && (~anticipate_right_seg_2[i])) begin
                            guard_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_BF16-1];
                            round_bit_seg_2[i] = mant_extended_seg_2[i][35-MANT_BF16-2];
                            sticky_bit_seg_2[i] = |{mant_extended_seg_2[i][35-MANT_BF16-3:0], r_sft_out_seg_2[i]};
                        end
                    end
                    default: begin
                        guard_bit_seg_2[i]  = 'dx;
                        round_bit_seg_2[i]  = 'dx;
                        sticky_bit_seg_2[i] = 'dx;
                    end
                endcase
                sticky_bit_seg_2[i] = sticky_bit_seg_2[i] | sticky_sft_out_addend[i];
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                guard_bit_seg_2  = 'dx;
                round_bit_seg_2  = 'dx;
                sticky_bit_seg_2 = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                guard_bit_seg_4[i] = mant_extended_seg_4[i][11-MANT_FP8-2];
                round_bit_seg_4[i] = mant_extended_seg_4[i][11-MANT_FP8-3];
                sticky_bit_seg_4[i] = |{mant_extended_seg_4[i][11-MANT_FP8-4:0], r_sft_out_seg_4[i]};
                if (normalize_case[i] == EXP_GT_LZA && (~anticipate_right_seg_4[i])) begin
                    guard_bit_seg_4[i] = mant_extended_seg_4[i][11-MANT_FP8-1];
                    round_bit_seg_4[i] = mant_extended_seg_4[i][11-MANT_FP8-2];
                    sticky_bit_seg_4[i] = |{mant_extended_seg_4[i][11-MANT_FP8-3:0], r_sft_out_seg_4[i]};
                end
                sticky_bit_seg_4[i] = sticky_bit_seg_4[i] | sticky_sft_out_addend[i];
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                guard_bit_seg_4  = 'dx;
                round_bit_seg_4  = 'dx;
                sticky_bit_seg_4 = 'dx;
            end
        end
    end

    logic        round_up_seg_1;
    logic [ 1:0] round_up_seg_2;
    logic [ 3:0] round_up_seg_4;
    logic [24:0] mant_round_up_seg_1;  //m+2(1 bit used for inhibit bit, 1 bit for carry out)
    logic [11:0] mant_round_up_seg_2                                                         [0:1];
    logic [ 3:0] mant_round_up_seg_4                                                         [0:3];
    logic [ 8:0] exp_round_up_seg_1;  //e+1
    logic [ 8:0] exp_round_up_seg_2                                                          [0:1];
    logic [ 5:0] exp_round_up_seg_4                                                          [0:3];

    always_comb begin
        if (seg_num == 'd1) begin
            case (round_mode)
                RM_NEAREST: begin
                    case (c_dtype)
                        FP16: begin
                            round_up_seg_1 = guard_bit_seg_1 & (round_bit_seg_1 | sticky_bit_seg_1) | mant_extended_seg_1[74-MANT_FP16-1];
                        end
                        BF16: begin
                            round_up_seg_1 = guard_bit_seg_1 & (round_bit_seg_1 | sticky_bit_seg_1) | mant_extended_seg_1[74-MANT_BF16-1];
                        end
                        FP32: begin
                            round_up_seg_1 = guard_bit_seg_1 & (round_bit_seg_1 | sticky_bit_seg_1) | mant_extended_seg_1[74-MANT_FP32-1];
                        end
                        default: begin
                            round_up_seg_1 = 'bx;
                        end
                    endcase
                end
                RM_TRUNC: round_up_seg_1 = 'b0;
                RM_PLUSINF:
                round_up_seg_1 = (guard_bit_seg_1 | round_bit_seg_1 | sticky_bit_seg_1) & (~result_sign[0]);
                RM_MINUSINF:
                round_up_seg_1 = (guard_bit_seg_1 | round_bit_seg_1 | sticky_bit_seg_1) & result_sign[0];
                default: round_up_seg_1 = 1'b0;
            endcase
        end else begin
            round_up_seg_1 = 'bx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                case (round_mode)
                    RM_NEAREST: begin
                        case (c_dtype)
                            FP16: begin
                                round_up_seg_2[i] = guard_bit_seg_2[i] & (round_bit_seg_2[i] | sticky_bit_seg_2[i]) | mant_extended_seg_2[i][35-MANT_FP16-1];
                            end
                            BF16: begin
                                round_up_seg_2[i] = guard_bit_seg_2[i] & (round_bit_seg_2[i] | sticky_bit_seg_2[i]) | mant_extended_seg_2[i][35-MANT_BF16-1];
                            end
                            default: round_up_seg_2[i] = 'bx;
                        endcase
                    end
                    RM_TRUNC: round_up_seg_2[i] = 'b0;
                    RM_PLUSINF:
                    round_up_seg_2[i] = (guard_bit_seg_2[i] | round_bit_seg_2[i] | sticky_bit_seg_2[i]) & (~result_sign[i]);
                    RM_MINUSINF:
                    round_up_seg_2[i] = (guard_bit_seg_2[i] | round_bit_seg_2[i] | sticky_bit_seg_2[i]) & result_sign[i];
                    default: round_up_seg_2[i] = 1'b0;
                endcase
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                round_up_seg_2[i] = 'bx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                case (round_mode)
                    RM_NEAREST:
                    round_up_seg_4[i] = guard_bit_seg_4[i] & (round_bit_seg_4[i] | sticky_bit_seg_4[i]) | mant_extended_seg_4[i][11-MANT_FP8-1];
                    RM_TRUNC: round_up_seg_4[i] = 'b0;
                    RM_PLUSINF:
                    round_up_seg_4[i] = (guard_bit_seg_4[i] | round_bit_seg_4[i] | sticky_bit_seg_4[i]) & (~result_sign[i]);
                    RM_MINUSINF:
                    round_up_seg_4[i] = (guard_bit_seg_4[i] | round_bit_seg_4[i] | sticky_bit_seg_4[i]) & result_sign[i];
                    default: round_up_seg_4[i] = 1'b0;
                endcase
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                round_up_seg_4[i] = 'bx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd1) begin
            mant_round_up_seg_1 = 'd0;
            exp_round_up_seg_1  = exp_seg_1 - lza_seg_1;
            // if (~anticipate_right_seg_1 && normalize_case[0] == EXP_GT_LZA) begin
            //     mant_round_up_seg_1 = mant_round_up_seg_1 >> 1;
            //     exp_round_up_seg_1  = exp_round_up_seg_1 + 'd1;
            // end
            case (c_dtype)
                FP16: begin
                    mant_round_up_seg_1[24-:MANT_FP16+2] = mant_extended_seg_1[74-:MANT_FP16+2];
                    if (~anticipate_right_seg_1 && normalize_case[0] == EXP_GT_LZA) begin
                        mant_round_up_seg_1 = mant_round_up_seg_1 >> 1;
                        exp_round_up_seg_1  = exp_round_up_seg_1 + 'd1;
                    end
                    if (round_up_seg_1) begin
                        mant_round_up_seg_1[24-:MANT_FP16+2] = mant_round_up_seg_1[24-:MANT_FP16+2] + 'd1;
                    end
                end
                BF16: begin
                    mant_round_up_seg_1[24-:MANT_BF16+2] = mant_extended_seg_1[74-:MANT_BF16+2];
                    if (~anticipate_right_seg_1 && normalize_case[0] == EXP_GT_LZA) begin
                        mant_round_up_seg_1 = mant_round_up_seg_1 >> 1;
                        exp_round_up_seg_1  = exp_round_up_seg_1 + 'd1;
                    end
                    if (round_up_seg_1) begin
                        mant_round_up_seg_1[24-:MANT_BF16+2] = mant_round_up_seg_1[24-:MANT_BF16+2] + 'd1;
                    end
                end
                FP32: begin
                    mant_round_up_seg_1[24-:MANT_FP32+2] = mant_extended_seg_1[74-:MANT_FP32+2];
                    if (~anticipate_right_seg_1 && normalize_case[0] == EXP_GT_LZA) begin
                        mant_round_up_seg_1 = mant_round_up_seg_1 >> 1;
                        exp_round_up_seg_1  = exp_round_up_seg_1 + 'd1;
                    end
                    if (round_up_seg_1) begin
                        mant_round_up_seg_1[24-:MANT_FP32+2] = mant_round_up_seg_1[24-:MANT_FP32+2] + 'd1;
                    end
                end
                default: begin
                    mant_round_up_seg_1 = 'dx;
                end
            endcase
            if (round_up_seg_1) begin
                if (mant_round_up_seg_1[24]) begin
                    exp_round_up_seg_1 = exp_round_up_seg_1 + 'd1;
                end
            end
        end else begin
            mant_round_up_seg_1 = 'dx;
            exp_round_up_seg_1  = 'dx;
        end
    end

    always_comb begin
        if (seg_num == 'd2) begin
            for (int i = 0; i < 2; i++) begin
                mant_round_up_seg_2[i] = 'd0;
                exp_round_up_seg_2[i]  = exp_seg_2[i] - lza_seg_2[i];
                case (c_dtype)
                    FP16: begin
                        mant_round_up_seg_2[i][11-:MANT_FP16+2] = mant_extended_seg_2[i][35-:MANT_FP16+2];
                        if (~anticipate_right_seg_2[i] && normalize_case[i] == EXP_GT_LZA) begin
                            mant_round_up_seg_2[i] = mant_round_up_seg_2[i] >> 1;
                            exp_round_up_seg_2[i]  = exp_round_up_seg_2[i] + 'd1;
                        end
                        if (round_up_seg_2[i]) begin
                            mant_round_up_seg_2[i][11-:MANT_FP16+2] = mant_round_up_seg_2[i][11-:MANT_FP16+2] + 'd1;
                        end
                    end
                    BF16: begin
                        mant_round_up_seg_2[i][11-:MANT_BF16+2] = mant_extended_seg_2[i][35-:MANT_BF16+2];
                        if (~anticipate_right_seg_2[i] && normalize_case[i] == EXP_GT_LZA) begin
                            mant_round_up_seg_2[i] = mant_round_up_seg_2[i] >> 1;
                            exp_round_up_seg_2[i]  = exp_round_up_seg_2[i] + 'd1;
                        end
                        if (round_up_seg_2[i]) begin
                            mant_round_up_seg_2[i][11-:MANT_BF16+2] = mant_round_up_seg_2[i][11-:MANT_BF16+2] + 'd1;
                        end
                    end
                    default: begin
                        mant_round_up_seg_2[i] = 'dx;
                    end
                endcase
                if (round_up_seg_2[i]) begin
                    if (mant_round_up_seg_2[i][11]) begin
                        exp_round_up_seg_2[i] = exp_round_up_seg_2[i] + 'd1;
                    end
                end
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                exp_round_up_seg_2[i]  = 'dx;
                mant_round_up_seg_2[i] = 'dx;
            end
        end
    end

    always_comb begin
        if (seg_num == 'd3) begin
            for (int i = 0; i < 4; i++) begin
                mant_round_up_seg_4[i][3-:MANT_FP8+2] = mant_extended_seg_4[i][11-:MANT_FP8+2];
                exp_round_up_seg_4[i] = exp_seg_4[i] - lza_seg_4[i];
                if (~anticipate_right_seg_4[i] && normalize_case[i] == EXP_GT_LZA) begin
                    mant_round_up_seg_4[i] = mant_round_up_seg_4[i] >> 1;
                    exp_round_up_seg_4[i]  = exp_round_up_seg_4[i] + 'd1;
                end
                if (round_up_seg_4[i]) begin
                    mant_round_up_seg_4[i][3-:MANT_FP8+2] = mant_round_up_seg_4[i][3-:MANT_FP8+2] + 'd1;
                    if (mant_round_up_seg_4[3]) begin
                        exp_round_up_seg_4[i] = exp_round_up_seg_4[i] + 'd1;
                    end
                end
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                exp_round_up_seg_4[i]  = 'dx;
                mant_round_up_seg_4[i] = 'dx;
            end
        end
    end

    always_comb begin
        for (int i = 0; i < 4; i++) begin
            overflow[i]  = 'b0;
            underflow[i] = 'b0;
            inexact[i]   = 'b0;
        end
        if (mix || c_dtype == FP32) begin
            inexact[0] = guard_bit_seg_1 | round_bit_seg_1 | sticky_bit_seg_1;
            case (c_dtype)
                INT32: begin
                    result = result_in[31:0];
                    inexact[0] = 'b0;
                    if (int_overflow_p) begin
                        result = result_in[31:0];
                        overflow[0] = 'b1;
                        inexact[0] = 'b1;
                    end
                    if (int_overflow_n) begin
                        result = result_in[31:0];
                        overflow[0] = 'b1;
                        inexact[0] = 'b1;
                    end
                end
                FP16: begin
                    case (normalize_case[0])
                        ZERO: result = 'd0;
                        INVALID: result = {16'd0, 1'b0, {15{1'b1}}};
                        INFINITY: begin
                            result = {16'd0, result_sign[0], {5{1'b1}}, 10'd0};
                            overflow[0] = 'b1;
                        end
                        EXP_LTE_ZERO, EXP_LTE_LZA: begin
                            if (mant_round_up_seg_1[23]) begin
                                result = {16'd0, result_sign[0], 5'd1, 10'd0};
                            end else begin
                                result = {16'd0, result_sign[0], 5'd0, mant_round_up_seg_1[22-:10]};
                                if(mant_round_up_seg_1[22-:10] == 'd0 && (guard_bit_seg_1 || round_bit_seg_1 || sticky_bit_seg_1)) begin
                                    underflow[0] = 'b1;
                                end
                            end
                        end
                        EXP_GT_LZA: begin
                            if (exp_round_up_seg_1 > 5'h1E) begin
                                result = {16'd0, result_sign[0], 5'h1F, 10'd0};
                                overflow[0] = 'b1;
                            end else begin
                                if (mant_round_up_seg_1[24]) begin
                                    result = {
                                        16'd0,
                                        result_sign[0],
                                        exp_round_up_seg_1[4:0],
                                        mant_round_up_seg_1[23-:10]
                                    };
                                end else begin
                                    result = {
                                        16'd0,
                                        result_sign[0],
                                        exp_round_up_seg_1[4:0],
                                        mant_round_up_seg_1[22-:10]
                                    };
                                end
                            end
                        end
                        default: result = 32'dx;
                    endcase
                end
                BF16: begin
                    case (normalize_case[0])
                        ZERO: result = 'd0;
                        INVALID: result = {16'd0, 1'b0, {15{1'b1}}};
                        INFINITY: begin
                            result = {16'd0, result_sign[0], {8{1'b1}}, 7'd0};
                            overflow[0] = 'b1;
                        end
                        EXP_LTE_ZERO, EXP_LTE_LZA: begin
                            if (mant_round_up_seg_1[23]) begin
                                result = {16'd0, result_sign[0], 8'd1, 7'd0};
                            end else begin
                                result = {16'd0, result_sign[0], 8'd0, mant_round_up_seg_1[22-:7]};
                                if(mant_round_up_seg_1[22-:7] == 'd0 && (guard_bit_seg_1 || round_bit_seg_1 || sticky_bit_seg_1)) begin
                                    underflow[0] = 'b1;
                                end
                            end
                        end
                        EXP_GT_LZA: begin
                            if (exp_round_up_seg_1 > 8'hFE) begin
                                result = {16'd0, result_sign[0], 8'hFF, 7'd0};
                                overflow[0] = 'b1;
                            end else begin
                                if (mant_round_up_seg_1[24]) begin
                                    result = {
                                        16'd0,
                                        result_sign[0],
                                        exp_round_up_seg_1[7:0],
                                        mant_round_up_seg_1[23-:7]
                                    };
                                end else begin
                                    result = {
                                        16'd0,
                                        result_sign[0],
                                        exp_round_up_seg_1[7:0],
                                        mant_round_up_seg_1[22-:7]
                                    };
                                end
                            end
                        end
                        default: result = 32'dx;
                    endcase
                end
                FP32: begin
                    case (normalize_case[0])
                        ZERO: result = 'd0;
                        INVALID: result = {1'b0, {31{1'b1}}};
                        INFINITY: begin
                            result = {result_sign[0], {8{1'b1}}, 23'd0};
                            overflow[0] = 'b1;
                        end
                        EXP_LTE_ZERO, EXP_LTE_LZA: begin
                            if (mant_round_up_seg_1[23]) begin
                                result = {result_sign[0], 8'd1, 23'd0};
                            end else begin
                                result = {result_sign[0], 8'd0, mant_round_up_seg_1[22-:23]};
                                if(mant_round_up_seg_1[22-:23] == 'd0 && (guard_bit_seg_1 || round_bit_seg_1 || sticky_bit_seg_1)) begin
                                    underflow[0] = 'b1;
                                end
                            end
                        end
                        EXP_GT_LZA: begin
                            if (exp_round_up_seg_1 > 8'hFE) begin
                                result = {result_sign[0], 8'hFF, 23'd0};
                                overflow[0] = 'b1;
                            end else begin
                                if (mant_round_up_seg_1[24]) begin
                                    result = {
                                        result_sign[0],
                                        exp_round_up_seg_1[7:0],
                                        mant_round_up_seg_1[23-:23]
                                    };
                                end else begin
                                    result = {
                                        result_sign[0],
                                        exp_round_up_seg_1[7:0],
                                        mant_round_up_seg_1[22-:23]
                                    };
                                end
                            end
                        end
                        default: result = 32'dx;
                    endcase
                end
                default: result = 32'dx;
            endcase
        end else begin
            case (c_dtype)
                FP16: begin
                    for (int i = 0; i < 2; i++) begin
                        case (normalize_case[i])
                            ZERO: result[16*i+:16] = 'd0;
                            INVALID: result[16*i+:16] = {1'b0, {15{1'b1}}};
                            INFINITY: begin
                                result[16*i+:16] = {result_sign[i], {5{1'b1}}, 10'd0};
                                overflow[i] = 'b1;
                            end
                            EXP_LTE_ZERO, EXP_LTE_LZA: begin
                                if (mant_round_up_seg_2[i][10]) begin
                                    result[16*i+:16] = {result_sign[i], 5'd1, 10'd0};
                                end else begin
                                    result[16*i+:16] = {
                                        result_sign[i], 5'd0, mant_round_up_seg_2[i][9-:10]
                                    };
                                    if(mant_round_up_seg_2[i][9-:10] == 'd0 && (guard_bit_seg_2[i] || round_bit_seg_2[i] || sticky_bit_seg_2[i])) begin
                                        underflow[i] = 'b1;
                                    end
                                end
                            end
                            EXP_GT_LZA: begin
                                if (exp_round_up_seg_2[i] > 5'h1E) begin
                                    result[16*i+:16] = {result_sign[i], 5'h1F, 10'd0};
                                    overflow[i] = 'b1;
                                end else begin
                                    if (mant_round_up_seg_2[i][11]) begin
                                        result[16*i+:16] = {
                                            result_sign[i],
                                            exp_round_up_seg_2[i][4:0],
                                            mant_round_up_seg_2[i][10-:10]
                                        };
                                    end else begin
                                        result[16*i+:16] = {
                                            result_sign[i],
                                            exp_round_up_seg_2[i][4:0],
                                            mant_round_up_seg_2[i][9-:10]
                                        };
                                    end
                                end
                            end
                            default: result[16*i+:16] = 16'dx;
                        endcase
                    end
                end
                BF16: begin
                    for (int i = 0; i < 2; i++) begin
                        case (normalize_case[i])
                            ZERO: result[16*i+:16] = 'd0;
                            INVALID: result[16*i+:16] = {1'b0, {15{1'b1}}};
                            INFINITY: begin
                                result[16*i+:16] = {result_sign[i], {8{1'b1}}, 7'd0};
                                overflow[i] = 'b1;
                            end
                            EXP_LTE_ZERO, EXP_LTE_LZA: begin
                                if (mant_round_up_seg_2[i][10]) begin
                                    result[16*i+:16] = {result_sign[i], 8'd1, 7'd0};
                                end else begin
                                    result[16*i+:16] = {
                                        result_sign[i], 8'd0, mant_round_up_seg_2[i][9-:7]
                                    };
                                    if(mant_round_up_seg_2[i][9-:7] == 'd0 && (guard_bit_seg_2[i] || round_bit_seg_2[i] || sticky_bit_seg_2[i])) begin
                                        underflow[i] = 'b1;
                                    end
                                end
                            end
                            EXP_GT_LZA: begin
                                if (exp_round_up_seg_2[i] > 8'hFE) begin
                                    result[16*i+:16] = {result_sign[i], 8'hFF, 7'd0};
                                    overflow[i] = 'b1;
                                end else begin
                                    if (mant_round_up_seg_2[i][11]) begin
                                        result[16*i+:16] = {
                                            result_sign[i],
                                            exp_round_up_seg_2[i][7:0],
                                            mant_round_up_seg_2[i][10-:7]
                                        };
                                    end else begin
                                        result[16*i+:16] = {
                                            result_sign[i],
                                            exp_round_up_seg_2[i][7:0],
                                            mant_round_up_seg_2[i][9-:7]
                                        };
                                    end
                                end
                            end
                            default: result[16*i+:16] = 16'dx;
                        endcase
                    end
                end
                FP8: begin
                    for (int i = 0; i < 4; i++) begin
                        case (normalize_case[i])
                            ZERO: result[8*i+:8] = 'd0;
                            INVALID: result[8*i+:8] = {1'b0, {7{1'b1}}};
                            INFINITY: begin
                                result[8*i+:8] = {result_sign[i], {5{1'b1}}, 2'd0};
                                overflow[i] = 'b1;
                            end
                            EXP_LTE_ZERO, EXP_LTE_LZA: begin
                                if (mant_round_up_seg_4[i][2]) begin
                                    result[8*i+:8] = {result_sign[i], 5'd1, 2'd0};
                                end else begin
                                    result[8*i+:8] = {
                                        result_sign[i], 5'd0, mant_round_up_seg_4[i][1-:2]
                                    };
                                    if(mant_round_up_seg_4[i][1-:2] == 'd0 && (guard_bit_seg_4[i] || round_bit_seg_4[i] || sticky_bit_seg_4[i])) begin
                                        underflow[i] = 'b1;
                                    end
                                end
                            end
                            EXP_GT_LZA: begin
                                if (exp_round_up_seg_4[i] > 5'h1E) begin
                                    result[8*i+:8] = {result_sign[i], 5'h1F, 2'd0};
                                    overflow[i] = 'b1;
                                end else begin
                                    if (mant_round_up_seg_4[i][3]) begin
                                        result[8*i+:8] = {
                                            result_sign[i],
                                            exp_round_up_seg_4[i][4:0],
                                            mant_round_up_seg_4[i][2-:2]
                                        };
                                    end else begin
                                        result[8*i+:8] = {
                                            result_sign[i],
                                            exp_round_up_seg_4[i][4:0],
                                            mant_round_up_seg_4[i][1-:2]
                                        };
                                    end
                                end
                            end
                            default: result[8*i+:8] = 8'dx;
                        endcase
                    end
                end
                default: result = 32'dx;
            endcase
        end
    end

endmodule
