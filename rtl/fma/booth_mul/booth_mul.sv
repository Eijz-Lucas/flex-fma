module booth_mul
    import fpu_pkg::*;
(
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [ 2:0] ab_dtype,
    input  logic        fp32_high,       //0: calculate low 12bit, 1: calculate high 12bit
    output logic [17:0] pp_0_s0  [0:3],
    output logic [24:0] pp_1_s0  [0:3]
);
    //booth mul input
    logic [ 4:0] a_55            [0:1];
    logic [ 4:0] b_55            [0:1];
    logic [ 8:0] a_95            [0:3];
    logic [ 4:0] b_95            [0:3];
    logic [ 8:0] a_99            [0:1];
    logic [ 8:0] b_99            [0:1];
    //booth mul result
    logic [ 9:0] pp_comp_55      [1:0] [1:0];
    logic [13:0] pp_comp_95      [3:0] [1:0];
    logic [17:0] pp_comp_99      [1:0] [1:0];
    //4-2 csa input
    logic [15:0] pp_comp_95_shift[3:0] [1:0];
    logic [24:0] pp_comp_5599    [3:0];
    logic [24:0] pp_comp_99_shift[1:0] [1:0];
    logic [15:0] pp_comp_95_o    [3:0];
    always_comb begin
        for (int i = 0; i < 2; i = i + 1) begin
            a_55[i] = 'd0;
            b_55[i] = 'd0;
            a_99[i] = 'd0;
            b_99[i] = 'd0;
        end
        for (int i = 0; i < 4; i = i + 1) begin
            a_95[i] = 'd0;
            b_95[i] = 'd0;
        end
        case (ab_dtype)
            INT4: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_99[i] = {{5{a[16*i+3]}}, a[16*i+:4]};
                    a_55[i] = {a[16*i+7], a[16*i+4+:4]};
                    a_95[2*i] = {{5{a[16*i+11]}}, a[16*i+8+:4]};
                    a_95[2*i+1] = {{5{a[16*i+15]}}, a[16*i+12+:4]};
                    b_99[i] = {{5{b[16*i+3]}}, b[16*i+:4]};
                    b_55[i] = {b[16*i+7], b[16*i+4+:4]};
                    b_95[2*i] = {{b[16*i+11], b[16*i+8+:4]}};
                    b_95[2*i+1] = {{b[16*i+15]}, b[16*i+12+:4]};
                end
            end
            INT8: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_99[i] = {a[16*i+7], a[16*i+:8]};
                    a_95[2*i] = {a[16*i+15], a[16*i+8+:8]};
                    a_95[2*i+1] = {a[16*i+15], a[16*i+8+:8]};
                    b_99[i] = {b[16*i+7], b[16*i+:8]};
                    b_95[2*i] = {1'b0, b[16*i+8+:4]};
                    b_95[2*i+1] = {b[16*i+15], b[16*i+12+:4]};
                end
            end
            FP8: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_55[i]   = {1'b0, a[16*i+:4]};
                    a_95[2*i] = {1'b0, a[16*i+8+:8]};
                    b_55[i]   = {1'b0, b[16*i+:4]};
                    b_95[2*i] = {1'b0, b[16*i+8+:4]};
                end
            end
            FP16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_55[i] = {1'b0, a[16*i+:4]};
                    a_99[i] = {1'b0, a[16*i+4+:8]};
                    a_95[2*i] = {1'b0, a[16*i+4+:8]};
                    a_95[2*i+1] = {1'b0, b[16*i+4+:8]};
                    b_55[i] = {1'b0, b[16*i+:4]};
                    b_99[i] = {1'b0, b[16*i+4+:8]};
                    b_95[2*i] = {1'b0, b[16*i+:4]};
                    b_95[2*i+1] = {1'b0, a[16*i+:4]};
                end
            end
            BF16: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_99[i] = {1'b0, a[16*i+:8]};
                    b_99[i] = {1'b0, b[16*i+:8]};
                end
            end
            FP32: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_99[i] = {1'b0, a[12*i+4+:8]};
                    a_55[i] = {1'b0, a[12*i+:4]};
                    a_95[2*i] = {1'b0, a[12*i+4+:8]};
                    b_95[2*i+1] = {1'b0, a[12*i+:4]};
                    if (~fp32_high) begin
                        b_99[i] = {1'b0, b[4+:8]};
                        b_55[i] = {1'b0, b[0+:4]};
                        a_95[2*i+1] = {1'b0, b[4+:8]};
                        b_95[2*i] = {1'b0, b[0+:4]};
                    end else begin
                        b_99[i] = {1'b0, b[12+4+:8]};
                        b_55[i] = {1'b0, b[12+:4]};
                        a_95[2*i+1] = {1'b0, b[12+4+:8]};
                        b_95[2*i] = {1'b0, b[12+:4]};
                    end
                end
            end
            default: begin
                for (int i = 0; i < 2; i = i + 1) begin
                    a_55[i] = 'd0;
                    b_55[i] = 'd0;
                    a_99[i] = 'd0;
                    b_99[i] = 'd0;
                end
                for (int i = 0; i < 4; i = i + 1) begin
                    a_95[i] = 'd0;
                    b_95[i] = 'd0;
                end
            end
        endcase
    end

    always_comb begin
        if (ab_dtype == INT8) begin
            for (int i = 0; i < 2; i = i + 1) begin
                pp_comp_95_shift[0][i] = {{2{pp_comp_95[0][i][13]}}, pp_comp_95[0][i]};
                pp_comp_95_shift[1][i] = {pp_comp_95[1][i][0+:12], 4'd0};
                pp_comp_95_shift[2][i] = {{2{pp_comp_95[2][i][13]}}, pp_comp_95[2][i]};
                pp_comp_95_shift[3][i] = {pp_comp_95[3][i][0+:12], 4'd0};
            end
        end else begin
            // for (int i = 0; i < 4; i = i + 1) begin
            //     for (int j = 0; j < 2; j = j + 1) begin
            //         pp_comp_95_shift[i][j] = {{2{pp_comp_95[i][j][13]}}, pp_comp_95[i][j]};
            //     end
            // end
            for(int i=0; i<4; i++) begin
                pp_comp_95_shift[i][0] = {2'd0, pp_comp_95[i][0]};
                pp_comp_95_shift[i][1] = {{2{pp_comp_95[i][0][13] | pp_comp_95[i][1][13]}}, pp_comp_95[i][1]};
            end
            // for(int i=0; i<2; i++) begin
            //     for(int j=0; j<2; j++) begin
            //         pp_comp_95_shift[2*j][i] = {{2{pp_comp_95[2*j][i][13] | pp_comp_95[2*j+1][i][13]}}, pp_comp_95[2*j][i]};
            //         pp_comp_95_shift[2*j+1][i] = {2'd0, pp_comp_95[2*j+1][i]};
            //     end
            // end
        end
    end

    always_comb begin
        if(ab_dtype == FP16 || ab_dtype == FP32) begin
            for(int i=0; i<2; i++) begin
                pp_comp_99_shift[i][0] = {pp_comp_99[i][0][16:0], 8'd0};
                pp_comp_99_shift[i][1] = {pp_comp_99[i][1][16:0], 8'd0};
            end
        end else begin
            for(int i=0; i<2; i++) begin
                pp_comp_99_shift[i][0] = {7'd0, pp_comp_99[i][0]};
                pp_comp_99_shift[i][1] = {{7{pp_comp_99[i][0][17] | pp_comp_99[i][1][17]}}, pp_comp_99[i][1]};
            end
        end
    end

    always_comb begin
        if (ab_dtype == FP16 || ab_dtype == FP32) begin
            for (int i = 0; i < 2; i = i + 1) begin
                pp_1_s0[2*i]   = pp_comp_5599[2*i];
                pp_1_s0[2*i+1] = pp_comp_5599[2*i+1] << 1;
            end
            for (int i = 0; i < 2; i++) begin
                pp_0_s0[2*i]   = {pp_comp_95_o[2*i][13:0], 4'd0};
                pp_0_s0[2*i+1] = {pp_comp_95_o[2*i+1][12:0], 5'd0};
            end
        end else begin
            for (int i = 0; i < 2; i = i + 1) begin
                pp_1_s0[2*i]   = pp_comp_5599[2*i];
                pp_1_s0[2*i+1] = pp_comp_5599[2*i+1] << 1;
            end
            for (int i = 0; i < 2; i = i + 1) begin
                pp_0_s0[2*i]   = {2'd0, pp_comp_95_o[2*i]};
                pp_0_s0[2*i+1] = {{2{(pp_comp_95_o[2*i][15] | pp_comp_95_o[2*i+1][14])}} ,pp_comp_95_o[2*i+1][14:0], 1'd0};
            end
        end
    end

    genvar i;
    generate
        for (i = 0; i < 2; i = i + 1) begin : gen_55_booth
            pp_comp_55 #(
                .a_width(5),
                .b_width(5)
            ) u_pp_comp_55 (
                .a      (a_55[i]),
                .b      (b_55[i]),
                .pp_comp(pp_comp_55[i])
            );
        end
        for (i = 0; i < 2; i = i + 1) begin : gen_99_booth
            pp_comp_99 #(
                .a_width(9),
                .b_width(9)
            ) u_pp_comp_99 (
                .a      (a_99[i]),
                .b      (b_99[i]),
                .pp_comp(pp_comp_99[i])
            );
        end
        for (i = 0; i < 4; i = i + 1) begin : gen_95_booth
            pp_comp_95 #(
                .a_width(9),
                .b_width(5)
            ) u_pp_comp_95 (
                .a      (a_95[i]),
                .b      (b_95[i]),
                .pp_comp(pp_comp_95[i])
            );
        end
    endgenerate

    generate
        for (i = 0; i < 2; i = i + 1) begin : gen_csa_42_9595
            csa_42 #(
                .width(16)
            ) u_csa_42 (
                .cin  (1'b0),
                .i0   (pp_comp_95_shift[2*i][0]),
                .i1   (pp_comp_95_shift[2*i][1]),
                .i2   (pp_comp_95_shift[2*i+1][0]),
                .i3   (pp_comp_95_shift[2*i+1][1]),
                .sum  (pp_comp_95_o[2*i]),
                .carry(pp_comp_95_o[2*i+1]),
                .cout ()
            );
        end
    endgenerate

    generate
        for (i = 0; i < 2; i = i + 1) begin : gen_csa_42_5599
            csa_42 #(
                .width(25)
            ) u_csa_42 (
                .cin  (1'b0),
                .i0   ({15'd0, pp_comp_55[i][0]}),
                .i1   ({{15{pp_comp_55[i][1][9] | pp_comp_55[i][0][9]}}, pp_comp_55[i][1]}),
                .i2   (pp_comp_99_shift[i][0]),
                .i3   (pp_comp_99_shift[i][1]),
                .sum  (pp_comp_5599[2*i]),
                .carry(pp_comp_5599[2*i+1]),
                .cout ()
            );
        end
    endgenerate
endmodule
