import fpu_pkg::*;
module lza (
    input  logic [74:0] addend_sum[0:1],
    input  logic [ 2:0] c_dtype,
    input  logic        mix,
    input  logic [ 2:0] ab_dtype,
    output logic [19:0] loc,              //fp8:5, fp16:6, bf16:6, fp32:7
    output logic [ 3:0] no_one
);
    logic [75:0] addend_sum_extend [0:1];
    logic [75:0] t_d;
    logic [75:0] g_d;
    logic [75:0] z_d;
    logic [75:0] f_s;
    logic [ 5:0] lod_seg_2         [0:1];
    logic [ 6:0] lod_seg_1;
    logic [ 4:0] leading_one_seg_4 [0:3];
    logic [ 9:0] leading_one_seg_2 [0:1];
    logic [19:0] leading_one_seg_1;

    logic [18:0] f_s_seg_4         [0:3];
    logic [37:0] f_s_seg_2         [0:1];
    logic [75:0] f_s_seg_1;

    logic [ 3:0] no_one_seg_4;
    logic [ 1:0] no_one_seg_2;
    logic        no_one_seg_1;

    logic [ 1:0] segment_num;

    always_comb begin
        addend_sum_extend[0] = {1'd0, addend_sum[0]};
        addend_sum_extend[1] = {(addend_sum[0][74] | addend_sum[1][74]), addend_sum[1]};
    end

    assign leading_one_seg_2[0] = {4'd0, lod_seg_2[0]};
    assign leading_one_seg_2[1] = {4'd0, lod_seg_2[1]};
    assign leading_one_seg_1 = {13'd0, lod_seg_1};

    always_comb begin
        if (mix || c_dtype == FP32) begin
            segment_num = 2'd1;
        end else if (~mix && c_dtype == FP8) begin
            segment_num = 2'd3;
        end else begin
            segment_num = 2'd2;
        end
    end

    always_comb begin
        f_s_seg_1 = f_s;
        case (c_dtype)
            FP16: begin
                f_s_seg_1 = {f_s[37:0], 38'd0};  //27+M+1
            end
            BF16: begin
                f_s_seg_1 = {f_s[34:0], 41'd0};
            end
            FP32: begin
                case (ab_dtype)
                    FP8: begin
                        f_s_seg_1 = {f_s[50:0], 25'd0};  //27+M+1
                    end
                    BF16: begin
                        f_s_seg_1 = {f_s[58:0], 17'd0};  //4m+M+7+1
                    end
                    FP16: begin
                        f_s_seg_1 = {f_s[70:0], 5'd0};
                    end
                    FP32: begin
                        f_s_seg_1 = {f_s[74:0], 1'd0};
                    end
                    default: f_s_seg_1 = 'dx;
                endcase
            end
            default: f_s_seg_1 = 'dx;
        endcase
        for (int i = 0; i < 4; i++) begin
            f_s_seg_4[i] = {f_s[19*i+:12], 7'd0};
        end
        if (c_dtype == FP16) begin
            for (int i = 0; i < 2; i++) begin
                f_s_seg_2[i] = {f_s[38*i+:36], 2'd0};
            end
        end else begin
            for (int i = 0; i < 2; i++) begin
                f_s_seg_2[i] = {f_s[38*i+:27], 11'd0};
            end
        end
    end

    always_comb begin
        no_one = 4'd0;
        case (segment_num)
            2'd1: begin
                loc = (leading_one_seg_1 == 'd0) ? 'd1 : leading_one_seg_1;
                no_one[0] = no_one_seg_1;
            end
            2'd2: begin
                for(int i=0; i<2; i++) begin
                    loc[10*i +: 10] = (leading_one_seg_2[i] == 'd0) ? 'd1 : leading_one_seg_2[i];
                    no_one[i] = no_one_seg_2[i];
                end
            end
            2'd3: begin
                for (int i = 0; i < 4; i++) begin
                    loc[5*i+:5] = (leading_one_seg_4[i] == 'd0) ? 'd1 : leading_one_seg_4[i];
                    no_one[i]   = no_one_seg_4[i];
                end
            end
            default: begin
                loc = 20'dx;
                no_one = 4'd0;
            end
        endcase
    end

    generate
        genvar i;
        for (i = 0; i < 76; i++) begin
            always @(*) begin
                t_d[i] = addend_sum_extend[0][i] ^ addend_sum_extend[1][i];
                g_d[i] = addend_sum_extend[0][i] && addend_sum_extend[1][i];
                z_d[i] = ~(addend_sum_extend[0][i] | addend_sum_extend[1][i]);
            end
        end
    endgenerate


    assign f_s[75] = (~t_d[74]) & t_d[74];

    generate
        genvar j;
        for (j = 1; j < 75; j++) begin
            always @(*) begin
                f_s[j]=  (t_d[j+1]& ((g_d[j]&(~z_d[j-1])) | (z_d[j]&(~g_d[j-1])) ) ) | ( (~t_d[j+1])&((z_d[j]&&(~z_d[j-1])) | ( g_d[j]&(~g_d[j-1]))) );
            end
        end
    endgenerate

    assign f_s[0] = t_d[1] & z_d[0] | (~t_d[1]) & (t_d[0] | g_d[0]);

    lod #(
        .LEN(76)
    ) u_lod_76 (
        .in_i       (f_s_seg_1),
        .first_one_o(lod_seg_1),
        .no_ones_o  (no_one_seg_1)
    );

    generate
        genvar k;
        for (k = 0; k < 4; k++) begin
            lod #(
                .LEN(19)
            ) u_lod_19 (
                .in_i       (f_s_seg_4[k]),
                .first_one_o(leading_one_seg_4[k]),
                .no_ones_o  (no_one_seg_4[k])
            );
        end
        for (k = 0; k < 2; k++) begin
            lod #(
                .LEN(38)
            ) u_lod_38 (
                .in_i       (f_s_seg_2[k]),
                .first_one_o(lod_seg_2[k]),
                .no_ones_o  (no_one_seg_2[k])
            );
        end
    endgenerate

endmodule
