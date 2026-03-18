import fma_pkg::*;
module mul (
    input logic [31:0] a_mant,
    input logic [31:0] b_mant,
    input logic [ 2:0] ab_dtype,

    output logic [17:0] mul_99_result_o   [1:0],
    output logic [ 9:0] mul_55_result_o   [1:0],
    output logic [13:0] mul_95_result_o   [3:0],
    output logic [35:0] mul_24_12_result_o
);

    generate
        // 9bits * 9 bits
        logic [ 8:0] mul_99_a     [1:0];
        logic [ 8:0] mul_99_b     [1:0];
        logic [17:0] mul_99_result[1:0];
        always_comb begin
            for (int i = 0; i < 2; i++) begin
                mul_99_result[i] = mul_99_a[i] * mul_99_b[i];
            end
        end

        // 5bits * 5bits
        logic [4:0] mul_55_a     [1:0];
        logic [4:0] mul_55_b     [1:0];
        logic [9:0] mul_55_result[1:0];
        always_comb begin
            for (int i = 0; i < 2; i++) begin
                mul_55_result[i] = mul_55_a[i] * mul_55_b[i];
            end
        end

        // 9bits * 5bits
        logic [ 8:0] mul_95_a     [3:0];
        logic [ 4:0] mul_95_b     [3:0];
        logic [13:0] mul_95_result[3:0];
        always_comb begin
            for (int i = 0; i < 4; i++) begin
                mul_95_result[i] = mul_95_a[i] * mul_95_b[i];
            end
        end

        logic [23:0] mul_24_12_a;
        logic [11:0] mul_24_12_b;
        logic [35:0] mul_24_12_result;
        if (STANDARD_FP32_ENABLE == 1) begin
            // 24bits * 12bits
            assign mul_24_12_result = mul_24_12_a * mul_24_12_b;
        end
    endgenerate

    always_comb begin
        for (int i = 0; i < 2; i = i + 1) begin
            mul_55_a[i] = 'd0;
            mul_55_b[i] = 'd0;
            mul_99_a[i] = 'd0;
            mul_99_b[i] = 'd0;
        end
        for (int i = 0; i < 4; i = i + 1) begin
            mul_95_a[i] = 'd0;
            mul_95_b[i] = 'd0;
        end
        mul_24_12_a = 'd0;
        mul_24_12_b = 'd0;
        case (ab_dtype)
            INT4: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    mul_99_a[i] = {{5{a_mant[16*i+3]}}, a_mant[16*i+:4]};
                    mul_55_a[i] = {a_mant[16*i+7], a_mant[16*i+4+:4]};
                    mul_95_a[2*i] = {{5{a_mant[16*i+11]}}, a_mant[16*i+8+:4]};
                    mul_95_a[2*i+1] = {{5{a_mant[16*i+15]}}, a_mant[16*i+12+:4]};
                    mul_99_b[i] = {{5{b_mant[16*i+3]}}, b_mant[16*i+:4]};
                    mul_55_b[i] = {b_mant[16*i+7], b_mant[16*i+4+:4]};
                    mul_95_b[2*i] = {{b_mant[16*i+11], b_mant[16*i+8+:4]}};
                    mul_95_b[2*i+1] = {{b_mant[16*i+15]}, b_mant[16*i+12+:4]};
                end
            end
            INT8: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    mul_99_a[i] = {a_mant[16*i+7], a_mant[16*i+:8]};
                    mul_95_a[2*i] = {a_mant[16*i+15], a_mant[16*i+8+:8]};
                    mul_95_a[2*i+1] = {a_mant[16*i+15], a_mant[16*i+8+:8]};
                    mul_99_b[i] = {b_mant[16*i+7], b_mant[16*i+:8]};
                    mul_95_b[2*i] = {1'b0, b_mant[16*i+8+:4]};
                    mul_95_b[2*i+1] = {b_mant[16*i+15], b_mant[16*i+12+:4]};
                end
            end
            FP8: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    mul_55_a[i]   = {1'b0, a_mant[16*i+:4]};
                    mul_95_a[2*i] = {1'b0, a_mant[16*i+8+:8]};
                    mul_55_b[i]   = {1'b0, b_mant[16*i+:4]};
                    mul_95_b[2*i] = {1'b0, b_mant[16*i+8+:4]};
                end
            end
            FP16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    mul_55_a[i] = {1'b0, a_mant[16*i+:4]};
                    mul_99_a[i] = {1'b0, a_mant[16*i+4+:8]};
                    mul_95_a[2*i] = {1'b0, a_mant[16*i+4+:8]};
                    mul_95_a[2*i+1] = {1'b0, b_mant[16*i+4+:8]};
                    mul_55_b[i] = {1'b0, b_mant[16*i+:4]};
                    mul_99_b[i] = {1'b0, b_mant[16*i+4+:8]};
                    mul_95_b[2*i] = {1'b0, b_mant[16*i+:4]};
                    mul_95_b[2*i+1] = {1'b0, a_mant[16*i+:4]};
                end
            end
            BF16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    mul_99_a[i] = {1'b0, a_mant[16*i+:8]};
                    mul_99_b[i] = {1'b0, b_mant[16*i+:8]};
                end
            end
            FP32: begin
                if (STANDARD_FP32_ENABLE == 1) begin
                    for (int i = 0; i < 2; i = i + 1) begin
                        mul_99_a[i] = {1'b0, a_mant[12*i+4+:8]};
                        mul_55_a[i] = {1'b0, a_mant[12*i+:4]};
                        mul_95_a[2*i] = {1'b0, a_mant[12*i+4+:8]};
                        mul_95_b[2*i+1] = {1'b0, a_mant[12*i+:4]};
                        mul_99_b[i] = {1'b0, b_mant[4+:8]};
                        mul_55_b[i] = {1'b0, b_mant[0+:4]};
                        mul_95_a[2*i+1] = {1'b0, b_mant[4+:8]};
                        mul_95_b[2*i] = {1'b0, b_mant[0+:4]};
                    end
                    mul_24_12_a = a_mant[23:0];
                    mul_24_12_b = b_mant[12+:12];
                end
            end
            default: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    mul_55_a[i] = 'd0;
                    mul_55_b[i] = 'd0;
                    mul_99_a[i] = 'd0;
                    mul_99_b[i] = 'd0;
                end
                for (int i = 0; i < 4; i = i + 1) begin
                    mul_95_a[i] = 'd0;
                    mul_95_b[i] = 'd0;
                end
            end
        endcase
    end

    always_comb begin
        for(int i=0; i<2; i++) begin
           mul_99_result_o = mul_99_result; 
           mul_55_result_o = mul_55_result;
        end
        for(int i=0; i<4; i++) begin
            mul_95_result_o = mul_95_result;
        end
        if (STANDARD_FP32_ENABLE) begin
            mul_24_12_result_o = mul_24_12_result;
        end
    end

endmodule
