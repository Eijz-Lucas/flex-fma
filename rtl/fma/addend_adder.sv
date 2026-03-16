import fpu_pkg::*;
module addend_adder (
    input  logic [73:0] postalign_mant_addend,
    input  logic [48:0] pp                   [0:1],
    input  logic        mix,
    input  logic [ 3:0] a_sign,
    input  logic [ 3:0] b_sign,
    input  logic [ 3:0] c_sign,
    input  logic [ 2:0] ab_dtype,
    input  logic [ 2:0] c_dtype,
    output logic [74:0] addend_sum           [0:1]   //fp8:12*4, fp16:36*2, bf16:27*2, fp32:75*1
);

    logic [74:0] addend_inv;
    /* devided into 4 segment: 18; 19; 19; 19
                    | ******18****** | ******19****** | ******19****** | ******19****** |
    multiple mode   |-------------------------------------------------------------------|
    fp8:            | *0*,**(3m+6)** | *0*,**(3m+6)** | *0*,**(3m+6)** | *0*,**(3m+6)** |
    fp16/bf16:      | ***0****,********(3m+6)******** | ***0****,********(3m+6)******** |
    fp32:           | ******************************(3m+6)***************************** |
    mix mode        |-------------------------------------------------------------------|
                    | ******************************(3m+6)***************************** |
     */
    logic [74:0] pp_arrange [0:1];
    logic [74:0] sign_bit;
    /* devided into 4 segment: 18; 19; 19; 19
    if ab_sign[i] is 1, the least 2 significant bit of corresponding segment is 10, other wise is 00
                    | ******18****** | ******19****** | ******19****** | ******19****** |
    multiple mode   |-------------------------------------------------------------------|
    fp8:            | *****0*****,10 | *****0*****,10 | *****0*****,10 | *****0*****,10 |
    fp16/bf16:      | *************0**************,10 | *************0**************,10 |
    fp32:           | ******************************0*******************************,10 |
     */
    logic [74:0] csa_42_o   [0:1];
    logic [ 3:0] ab_sign;
    assign ab_sign = a_sign ^ b_sign;
    assign addend_sum[0] = csa_42_o[0];
    assign addend_sum[1] = csa_42_o[1] << 1;

    always_comb begin
        sign_bit = 'd0;
        if(~mix) begin
            /* verilator lint_off CASEINCOMPLETE */
            case(c_dtype)
                FP8: begin
                    for(int i=0; i<4; i++) begin
                        if(ab_sign[i]) begin
                            sign_bit[19*i+1] = 1'b1;
                        end
                        if(c_sign[i]) begin
                            sign_bit[19*i] = 1'b1;
                        end
                    end
                end
                FP16, BF16: begin
                    for(int i=0; i<2; i++) begin
                        if(ab_sign[i]) begin
                            sign_bit[38*i+1] = 1'b1;
                        end
                        if(c_sign[i]) begin
                            sign_bit[38*i] = 1'b1;
                        end
                    end
                end
                FP32: begin
                    if(ab_sign[0]) begin
                        sign_bit[1] = 1'b1; 
                    end
                    if(c_sign[0]) begin
                        sign_bit[0] = 1'b1;
                    end
                end
                default: sign_bit = 'dx;
            endcase
            /* verilator lint_on CASEINCOMPLETE */
        end    
    end
    
    always_comb begin
        addend_inv = 75'd0;
        if (~mix) begin
            unique case (c_dtype)
                FP8: begin
                    for (int i = 0; i < 4; i++) begin
                        if (c_sign[i]) begin
                            addend_inv[19*i+:12] = ~{1'b0, postalign_mant_addend[11*i+:11]};
                        end else begin
                            addend_inv[19*i+:12] = {1'b0, postalign_mant_addend[11*i+:11]};
                        end
                    end
                end
                FP16: begin
                    for (int i = 0; i < 2; i++) begin
                        if (c_sign[i]) begin
                            addend_inv[38*i+:36] = ~{1'b0, postalign_mant_addend[35*i+:35]};
                        end else begin
                            addend_inv[38*i+:36] = {1'b0, postalign_mant_addend[35*i+:35]};
                        end
                    end
                end
                BF16: begin
                    for (int i = 0; i < 2; i++) begin
                        if (c_sign[i]) begin
                            addend_inv[38*i+:27] = ~{1'b0, postalign_mant_addend[26*i+:26]};
                        end else begin
                            addend_inv[38*i+:27] = {1'b0, postalign_mant_addend[26*i+:26]};
                        end
                    end
                end
                FP32: begin
                    if (c_sign[0]) begin
                        addend_inv[74:0] = ~{1'b0, postalign_mant_addend[73:0]};
                    end else begin
                        addend_inv[74:0] = {1'b0, postalign_mant_addend[73:0]};
                    end
                end
                default: begin
                    addend_inv = 75'dx;
                end
            endcase
        end else begin
            if (c_sign[0]) begin
                addend_inv = ~{1'b0, postalign_mant_addend[73:0]} + 'd1;
            end else begin
                addend_inv = {1'b0, postalign_mant_addend[73:0]};
            end
        end
    end

    always_comb begin
        for (int i = 0; i < 2; i++) begin
            pp_arrange[i] = 75'd0;
        end
        if (~mix) begin
            unique case (ab_dtype)
                FP8: begin
                    for (int j = 0; j < 4; j++) begin
                        pp_arrange[0][19*j+:12] = {5'd0, pp[0][7*j+:7]};
                        pp_arrange[1][19*j+:12] = {{5{pp[1][7*j+6] | pp[0][7*j+6]}}, pp[1][7*j+:7]};
                        if (ab_sign[j]) begin
                            pp_arrange[0][19*j+:12] = ~pp_arrange[0][19*j+:12];
                            pp_arrange[1][19*j+:12] = ~pp_arrange[1][19*j+:12];
                        end
                    end
                end
                FP16: begin
                    for (int j = 0; j < 2; j++) begin
                        pp_arrange[0][38*j+:36] = {
                            13'd0, pp[0][23*j+:23]
                        };
                        pp_arrange[1][38*j+:36] = {
                            {13{(pp[1][23*j+22] | pp[0][23*j+22])}}, pp[1][23*j+:23]
                        };
                        if(ab_sign[j]) begin
                            pp_arrange[0][38*j+:36] = ~pp_arrange[0][38*j+:36];
                            pp_arrange[1][38*j+:36] = ~pp_arrange[1][38*j+:36];
                        end
                    end
                end
                BF16: begin
                    for (int j = 0; j < 2; j++) begin
                        pp_arrange[0][38*j+:27] = {10'd0, pp[0][17*j+:17]};
                        pp_arrange[1][38*j+:27] = {
                            {10{pp[0][17*j+16] | pp[1][17*j+16]}}, pp[1][17*j+:17]
                        };
                        if(ab_sign[j]) begin
                            pp_arrange[0][38*j+:27] = ~pp_arrange[0][38*j+:27];    
                            pp_arrange[1][38*j+:27] = ~pp_arrange[1][38*j+:27];    
                        end
                    end
                end
                FP32: begin
                    pp_arrange[0] = {26'd0, pp[0]};
                    pp_arrange[1] = {{26{pp[0][48] | pp[1][48]}}, pp[1]};
                    if(ab_sign[0]) begin
                        pp_arrange[0] = ~pp_arrange[0];
                        pp_arrange[1] = ~pp_arrange[1];
                    end
                end
                default: begin
                    for (int i = 0; i < 2; i++) begin
                        pp_arrange[i] = 75'dx;
                    end
                end
            endcase
        end else begin
            for (int i = 0; i < 2; i++) begin
                pp_arrange[0] = {26'd0, pp[0]};
                pp_arrange[1] = {{26{pp[0][47] | pp[1][47]}}, pp[1]};
            end
        end
    end

    csa_42 #(
        .width(75)
    ) u_csa_42 (
        .i0   (pp_arrange[0]),
        .i1   (pp_arrange[1]),
        .i2   (addend_inv),
        .i3   (sign_bit),
        .cin  (1'b0),
        .sum  (csa_42_o[0]),
        .carry(csa_42_o[1]),
        .cout ()
    );
endmodule
