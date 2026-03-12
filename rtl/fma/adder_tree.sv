import fpu_pkg::*;
module adder_tree (
    input logic       mix,
    input logic [2:0] c_dtype,
    input logic [2:0] ab_dtype,
    input logic [3:0] a_sign,
    input logic [3:0] b_sign,

    input logic [27:0] shift_amount_prod,
    input logic [ 3:0] rshift_stop_prod,

    input logic [17:0] pp_0_s0[0:3],
    input logic [24:0] pp_1_s0[0:3],
    input logic [36:0] pp_fp32_low[0:1],  // low 36bit partial product for fp32 multiplication， 1 bit for sign bit 

    output logic [48:0] pp_final      [0:1],
    output logic        sticky_sft_out
);

    logic [47:0] pp_aligner_input[0:1];  //input to product aligne
    logic [95:0] pp_aligner_output[0:1];  //output of product aligner
    logic [24:0] pp_comp_s0_input[0:7];  //compressor s0 input
    logic [24:0] pp_comp_s0_output[0:3];  //compressor s0 output
    logic [26:0] pp_comp_s1_input [0:7];  //compressor s1 input 24+2+1; 2 is for carry; 1 is for sign bit
    logic [26:0] pp_comp_s1_output[0:3];  //compressor s1 output
    logic [45:0] pp_comp_s2_input[0:3];  //compressor s2 input 44+1+1; a 1 is for carry; a 1 is for sign bit
    logic [45:0] pp_comp_s2_output[0:1];  //compressor s2 output
    logic [48:0] pp_comp_s3_input[0:3];  //compressor s3 input
    logic [48:0] pp_comp_s3_output[0:1];  //compressor s3 output
    logic [47:0] pp_inv[0:1];  //inv output
    /* used only for multiple mode
    fp8:
    -----------------------------------------------
    carry | ***7*** | ***7*** | ***7*** | ***7*** |
    sum   | ***7*** | ***7*** | ***7*** | ***7*** |
    -----------------------------------------------
    fp16:
    -------------------------------------
    carry | ***(2m+3)*** | ***(2m+3)*** | 
    sum   | ***(2m+3)*** | ***(2m+3)*** | 
    */
    logic [3:0] ab_sign;
    logic [2:0] sign_num;

    assign ab_sign = a_sign ^ b_sign;

    always_comb begin
        case (ab_sign)
            4'b0000: sign_num = 3'd0;
            4'b0001, 4'b0010, 4'b0100, 4'b1000: sign_num = 3'd1;
            4'b0011, 4'b0110, 4'b1100, 4'b0101, 4'b1010, 4'b1001: sign_num = 3'd2;
            4'b0111, 4'b1011, 4'b1101, 4'b1110: sign_num = 3'd3;
            4'b1111: sign_num = 3'd4;
            default: sign_num = 3'd0;
        endcase
    end

    //pp_comp_s0_input
    always_comb begin
        for (int i = 0; i < 2; i++) begin
            pp_comp_s0_input[4*i]   = pp_1_s0[2*i];
            pp_comp_s0_input[4*i+1] = pp_1_s0[2*i+1];
            // pp_comp_s0_input[4*i+2] = {{9{pp_0_s0[2*i][15]}}, pp_0_s0[2*i]};
            // pp_comp_s0_input[4*i+3] = {{9{pp_0_s0[2*i+1][15]}}, pp_0_s0[2*i+1]};
            pp_comp_s0_input[4*i+2] = {7'd0, pp_0_s0[2*i]};
            pp_comp_s0_input[4*i+3] = {{7{pp_0_s0[2*i+1][17] | pp_0_s0[2*i][17]}}, pp_0_s0[2*i+1]};
        end
    end

    //aligner input
    always_comb begin
        case (ab_dtype)
            FP8: begin
                for (int i = 0; i < 2; i++) begin
                    pp_aligner_input[i] = {
                        24'd0,
                        pp_0_s0[i+2][5:0],
                        pp_1_s0[i+2][5:0],
                        pp_0_s0[i][5:0],
                        pp_1_s0[i][5:0]
                    };
                end
            end
            FP16: begin
                // pp_aligner_input[0] = {
                //     4'd0, pp_comp_s0_output[2][21:0], pp_comp_s0_output[0][21:0]
                // };
                // pp_aligner_input[1] = {
                //     4'd0, pp_comp_s0_output[3][20:0], 1'd0, pp_comp_s0_output[1][20:0], 1'd0
                // };
                pp_aligner_input[0] = {
                    4'd0, pp_comp_s2_output[1][21:0], pp_comp_s2_output[0][21:0]
                };
                pp_aligner_input[1] = 'd0;
            end
            BF16: begin
                // pp_aligner_input[0] = {
                //     16'd0, pp_comp_s0_output[2][15:0], pp_comp_s0_output[0][15:0]
                // };
                // pp_aligner_input[1] = {
                //     16'd0, pp_comp_s0_output[3][14:0], 1'd0, pp_comp_s0_output[1][14:0], 1'd0
                // };
                pp_aligner_input[0] = {
                    16'd0, pp_comp_s2_output[1][15:0], pp_comp_s2_output[0][15:0]
                };
                pp_aligner_input[1] = 'd0;
            end
            default: begin
                for (int i = 0; i < 2; i++) begin
                    pp_aligner_input[i] = 48'dx;
                end
            end
        endcase
    end

    //pp_comp_s1_input
    always_comb begin
        if (ab_dtype == FP8) begin
            for (int i = 0; i < 2; i++) begin
                pp_comp_s1_input[4*i]   = {3'd0, pp_aligner_output[0][48*i+:24]};
                pp_comp_s1_input[4*i+1] = {3'd0, pp_aligner_output[1][48*i+:24]};
                pp_comp_s1_input[4*i+2] = {3'd0, pp_aligner_output[0][48*i+24+:24]};
                pp_comp_s1_input[4*i+3] = {3'd0, pp_aligner_output[1][48*i+24+:24]};
            end
            for (int i = 0; i < 4; i++) begin
                if (ab_sign[i]) begin
                    pp_comp_s1_input[2*i]   = ~pp_comp_s1_input[2*i];
                    pp_comp_s1_input[2*i+1] = ~pp_comp_s1_input[2*i+1];
                end
            end
        end else begin
            for (int i = 0; i < 8; i++) begin
                pp_comp_s1_input[i] = 'd0;
            end
        end
    end

    //pp_comp_s2_input
    always_comb begin
        case (ab_dtype)
            FP8: begin
                for (int i = 0; i < 2; i++) begin
                    pp_comp_s2_input[2*i] = {19'd0, pp_comp_s1_output[2*i]};
                    pp_comp_s2_input[2*i+1] = {
                        {19{pp_comp_s1_output[2*i+1][25] | pp_comp_s1_output[2*i][26]}},
                        pp_comp_s1_output[2*i+1][25:0],
                        1'd0
                    };
                end
            end
            INT4, INT8: begin
                // for (int i = 0; i < 2; i++) begin
                //     pp_comp_s2_input[2*i] = {
                //         {21{pp_comp_s0_output[2*i][24]}}, pp_comp_s0_output[2*i]
                //     };
                //     pp_comp_s2_input[2*i+1] = {
                //         {21{pp_comp_s0_output[2*i+1][23]}}, pp_comp_s0_output[2*i+1][23:0], 1'd0
                //     };
                // end
                for (int i = 0; i < 2; i++) begin
                    pp_comp_s2_input[2*i] = {{21'd0}, pp_comp_s0_output[2*i]};
                    pp_comp_s2_input[2*i+1] = {
                        {21{pp_comp_s0_output[2*i+1][23] | pp_comp_s0_output[2*i][24]}},
                        pp_comp_s0_output[2*i+1][23:0],
                        1'd0
                    };
                end
            end
            FP16, BF16: begin
                // for (int i = 0; i < 2; i++) begin
                //     pp_comp_s2_input[2*i]   = {2'd0, pp_aligner_output[0][0+44*i+:44]};
                //     pp_comp_s2_input[2*i+1] = {2'd0, pp_aligner_output[1][0+44*i+:44]};
                // end
                // for (int i = 0; i < 2; i++) begin
                //     if (ab_sign[i]) begin
                //         pp_comp_s2_input[2*i]   = ~pp_comp_s2_input[2*i];
                //         pp_comp_s2_input[2*i+1] = ~pp_comp_s2_input[2*i+1];
                //     end else begin
                //         pp_comp_s2_input[2*i]   = pp_comp_s2_input[2*i];
                //         pp_comp_s2_input[2*i+1] = pp_comp_s2_input[2*i+1];
                //     end
                // end
                for (int i = 0; i < 2; i++) begin
                    pp_comp_s2_input[2*i] = {{21'd0}, pp_comp_s0_output[2*i]};
                    pp_comp_s2_input[2*i+1] = {
                        {21{pp_comp_s0_output[2*i+1][23] | pp_comp_s0_output[2*i][24]}},
                        pp_comp_s0_output[2*i+1][23:0],
                        1'd0
                    };
                end
            end
            // BF16: begin
            //     for (int i = 0; i < 2; i++) begin
            //         pp_comp_s2_input[2*i]   = {14'd0, pp_aligner_output[0][0+32*i+:32]};
            //         pp_comp_s2_input[2*i+1] = {14'd0, pp_aligner_output[1][0+32*i+:32]};
            //     end
            //     for (int i = 0; i < 2; i++) begin
            //         if (ab_sign[i]) begin
            //             pp_comp_s2_input[2*i]   = ~pp_comp_s2_input[2*i];
            //             pp_comp_s2_input[2*i+1] = ~pp_comp_s2_input[2*i+1];
            //         end else begin
            //             pp_comp_s2_input[2*i]   = pp_comp_s2_input[2*i];
            //             pp_comp_s2_input[2*i+1] = pp_comp_s2_input[2*i+1];
            //         end
            //     end
            // end
            FP32: begin
                pp_comp_s2_input[0] = {
                    {21{pp_comp_s0_output[0][24] | pp_comp_s0_output[1][23]}}, pp_comp_s0_output[0]
                };
                pp_comp_s2_input[1] = {21'd0, pp_comp_s0_output[1][23:0], 1'd0};
                pp_comp_s2_input[2] = {
                    {9{pp_comp_s0_output[2][24] | pp_comp_s0_output[3][23]}},
                    pp_comp_s0_output[2],
                    12'd0
                };
                pp_comp_s2_input[3] = {9'd0, pp_comp_s0_output[3][23:0], 13'd0};
            end
            default: begin
                for (int i = 0; i < 4; i++) begin
                    pp_comp_s2_input[i] = 46'd0;
                end
            end
        endcase
    end

    //pp_comp_s3_input
    // always_comb begin
    //     if (ab_dtype == FP32) begin
    //         pp_comp_s3_input[0] = {pp_comp_s2_output[0][36:0], 12'd0};
    //         pp_comp_s3_input[1] = {pp_comp_s2_output[1][35:0], 13'd0};
    //         pp_comp_s3_input[2] = {12'd0, pp_fp32_low[0]};
    //         pp_comp_s3_input[3] = {{12{pp_fp32_low[1][36] | pp_fp32_low[0][36]}}, pp_fp32_low[1]};
    //     end else begin
    //         pp_comp_s3_input[0] = {3'd0, pp_comp_s2_output[0]};
    //         pp_comp_s3_input[1] = {
    //             {3{pp_comp_s2_output[1][44] | pp_comp_s2_output[0][45]}},
    //             pp_comp_s2_output[1][44:0],
    //             1'd0
    //         };
    //         pp_comp_s3_input[2] = {46'd0, sign_num};
    //         pp_comp_s3_input[3] = {46'd0, sign_num};  //both carry and sum nead +1 when reverse
    //     end
    // end
    // always_comb begin
    //     if (ab_dtype == FP32) begin
    //         pp_comp_s3_input[0] = {pp_comp_s2_output[0][36:0], 12'd0};
    //         pp_comp_s3_input[1] = {pp_comp_s2_output[1][36:0], 12'd0};
    //         pp_comp_s3_input[2] = {12'd0, pp_fp32_low[0]};
    //         pp_comp_s3_input[3] = {{12{pp_fp32_low[1][36] | pp_fp32_low[0][36]}}, pp_fp32_low[1]};
    //     end else if(c_dtype == INT32) begin
    //         pp_comp_s3_input[0] = {3'd0, pp_comp_s2_output[0]};
    //         pp_comp_s3_input[1] = {3'd0, pp_comp_s2_output[1]};
    //         pp_comp_s3_input[2] = {49'd0};
    //         pp_comp_s3_input[3] = {49'd0};
    //     end else begin
    //         for(int i=0; i<2; i++) begin
    //             pp_comp_s3_input[i] = {5'd0, pp_aligner_output[0][44*i +: 44]}; //FIXME judge ab_dtype
    //             if(ab_sign[i]) begin
    //                 pp_comp_s3_input[i] = ~pp_comp_s3_input[i];
    //             end
    //         end
    //         pp_comp_s3_input[2] = {46'd0, sign_num};
    //         pp_comp_s3_input[3] = {49'd0}; 
    //     end
    // end

    always_comb begin
        unique case (1'b1)
            (ab_dtype == FP32): begin
                pp_comp_s3_input[0] = {pp_comp_s2_output[0][36:0], 12'd0};
                pp_comp_s3_input[1] = {pp_comp_s2_output[1][36:0], 12'd0};
                pp_comp_s3_input[2] = {12'd0, pp_fp32_low[0]};
                pp_comp_s3_input[3] = {
                    {12{pp_fp32_low[1][36] | pp_fp32_low[0][36]}}, pp_fp32_low[1]
                };
            end
            (c_dtype == INT32): begin
                pp_comp_s3_input[0] = {3'd0, pp_comp_s2_output[0]};
                pp_comp_s3_input[1] = {3'd0, pp_comp_s2_output[1]};
                pp_comp_s3_input[2] = {49'd0};
                pp_comp_s3_input[3] = {49'd0};
            end
            (ab_dtype == FP16): begin
                for (int i = 0; i < 2; i++) begin
                    pp_comp_s3_input[i] = {5'd0, pp_aligner_output[0][44*i+:44]};
                    if (ab_sign[i]) begin
                        pp_comp_s3_input[i] = ~pp_comp_s3_input[i];
                    end
                end
                pp_comp_s3_input[2] = {46'd0, sign_num};
                pp_comp_s3_input[3] = {49'd0};
            end
            (ab_dtype == BF16): begin
                for (int i = 0; i < 2; i++) begin
                    pp_comp_s3_input[i] = {5'd0, pp_aligner_output[0][32*i+:32]};
                    if (ab_sign[i]) begin
                        pp_comp_s3_input[i] = ~pp_comp_s3_input[i];
                    end
                end
                pp_comp_s3_input[2] = {46'd0, sign_num};
                pp_comp_s3_input[3] = {49'd0};
            end
        endcase
    end
    //inv
    always_comb begin
        if (~mix) begin
            for (int i = 0; i < 2; i++) begin
                pp_inv[i] = 48'd0;
            end
            case (ab_dtype)
                FP8: begin
                    for (int i = 0; i < 2; i++) begin
                        pp_inv[0][14*i+:7]   = {pp_1_s0[2*i][6:0]};
                        pp_inv[1][14*i+:7]   = {pp_1_s0[2*i+1][6:0]};
                        pp_inv[0][14*i+7+:7] = {pp_0_s0[2*i][6:0]};
                        pp_inv[1][14*i+7+:7] = {pp_0_s0[2*i+1][6:0]};
                    end
                end
                FP16: begin
                    for (int i = 0; i < 2; i++) begin
                        pp_inv[0][23*i+:23] = {pp_comp_s0_output[2*i][22:0]};
                        pp_inv[1][23*i+:23] = {pp_comp_s0_output[2*i+1][21:0], 1'd0};
                    end
                end
                BF16: begin
                    for (int i = 0; i < 2; i++) begin
                        pp_inv[0][17*i+:17] = pp_comp_s0_output[2*i][16:0];
                        pp_inv[1][17*i+:17] = {pp_comp_s0_output[2*i+1][15:0], 1'd0};
                    end
                end
                default: begin
                    pp_inv[0] = 48'dx;
                    pp_inv[1] = 48'dx;
                end
            endcase
        end else begin
            for (int i = 0; i < 2; i++) begin
                pp_inv[i] = 48'dx;
            end
        end
    end

    genvar i;
    product_aligner u_product_aligner (
        .mix              (mix),
        .c_dtype          (c_dtype),
        .ab_dtype         (ab_dtype),
        .mant_prod_sum    (pp_aligner_input[0]),
        .mant_prod_carry  (pp_aligner_input[1]),
        .shift_amount_prod(shift_amount_prod),
        .rshift_stop_prod (rshift_stop_prod),

        .postalign_prod_sum  (pp_aligner_output[0]),
        .postalign_prod_carry(pp_aligner_output[1]),
        .sticky_sft_out      (sticky_sft_out)
    );
    generate
        for (i = 0; i < 2; i = i + 1) begin : gen_csa_42_s0
            csa_42 #(
                .width(25)
            ) u_csa_42_s1 (
                .cin  (1'b0),
                .i0   (pp_comp_s0_input[4*i]),
                .i1   (pp_comp_s0_input[4*i+1]),
                .i2   (pp_comp_s0_input[4*i+2]),
                .i3   (pp_comp_s0_input[4*i+3]),
                .sum  (pp_comp_s0_output[2*i]),
                .carry(pp_comp_s0_output[2*i+1]),
                .cout ()
            );
        end
    endgenerate

    generate
        for (i = 0; i < 2; i = i + 1) begin : gen_csa_42_s1
            csa_42 #(
                .width(27)
            ) u_csa_42_s1 (
                .cin  (1'b0),
                .i0   (pp_comp_s1_input[4*i]),
                .i1   (pp_comp_s1_input[4*i+1]),
                .i2   (pp_comp_s1_input[4*i+2]),
                .i3   (pp_comp_s1_input[4*i+3]),
                .sum  (pp_comp_s1_output[2*i]),
                .carry(pp_comp_s1_output[2*i+1]),
                .cout ()
            );
        end
    endgenerate

    // csa_42 #(
    //     .width(46)
    // ) u_csa_42_s2 (
    //     .cin  (1'b0),
    //     .i0   (pp_comp_s2_input[0]),
    //     .i1   (pp_comp_s2_input[1]),
    //     .i2   (pp_comp_s2_input[2]),
    //     .i3   (pp_comp_s2_input[3]),
    //     .sum  (pp_comp_s2_output[0]),
    //     .carry(pp_comp_s2_output[1]),
    //     .cout ()
    // );
    assign pp_comp_s2_output[0] = pp_comp_s2_input[0] + pp_comp_s2_input[1];
    assign pp_comp_s2_output[1] = pp_comp_s2_input[2] + pp_comp_s2_input[3];

    csa_42 #(
        .width(49)
    ) u_csa_42_s3 (
        .cin  (1'b0),
        .i0   (pp_comp_s3_input[0]),
        .i1   (pp_comp_s3_input[1]),
        .i2   (pp_comp_s3_input[2]),
        .i3   (pp_comp_s3_input[3]),
        .sum  (pp_comp_s3_output[0]),
        .carry(pp_comp_s3_output[1]),
        .cout ()
    );

    always_comb begin
        if (mix || ab_dtype == FP32) begin
            pp_final[0] = pp_comp_s3_output[0];
            pp_final[1] = {pp_comp_s3_output[1][47:0], 1'd0};
        end else begin
            for (int i = 0; i < 2; i++) begin
                pp_final[i] = {1'd0, pp_inv[i]};
            end
        end
    end

endmodule
