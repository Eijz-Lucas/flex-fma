module pp_comp_55 #(
    parameter a_width = 5,
    parameter b_width = 5
)(
    input logic [a_width-1:0] a,
    input logic [b_width-1:0] b,
    output logic [a_width+b_width-1:0] pp_comp [0:1]
);
    localparam b_code_width = 7; //add sign bit before msb;add 0 after lsb
    localparam encode_num = 3; //number of booth encoders/partial products

    logic [a_width+1:0] pp_gen [0:encode_num-1]; //partial products has one more bit than multiplicand
    logic [a_width+b_width-1:0] pp [0:encode_num-1];
    logic [b_code_width-1:0] b_code;
    logic [a_width+b_width-1:0] pp_comp_0, pp_comp_1;

    assign b_code = {b[b_width-1], b, 1'b0};
    assign pp[0] = {{3{pp_gen[0][a_width+1]}}, pp_gen[0]};
    assign pp[1] = {{1{pp_gen[1][a_width+1]}},pp_gen[1],2'd0};
    assign pp[2] = {pp_gen[2][a_width:0],4'd0};
    assign pp_comp[0] = pp_comp_0;
    assign pp_comp[1] = {pp_comp_1[a_width+b_width-2:0], 1'b0};

    genvar i;

    generate
        for (i = 0; i < encode_num; i++) begin : pp_gen_55
            booth_encoder_simple #(
                .multiplicand_width(a_width)
            ) u_booth_encoder_55(
                .code(b_code[2*i+2:2*i]),
                .multiplicand(a),
                .pp(pp_gen[i])
            );
        end
    endgenerate

    csa_32 #(
        .width(a_width+b_width)
    ) u_csa_32_55 (
        .i0(pp[0]),
        .i1(pp[1]),
        .i2(pp[2]),
        .s(pp_comp_0),
        .c(pp_comp_1)
    );

endmodule

module pp_comp_95 #(
    parameter a_width = 9,
    parameter b_width = 5
)(
    input logic [a_width-1:0] a,
    input logic [b_width-1:0] b,
    output logic [a_width+b_width-1:0] pp_comp [0:1]
);
    localparam b_code_width = 7; //add sign bit before msb;add 0 after lsb
    localparam encode_num = 3; //number of booth encoders/partial products

    logic [a_width+1:0] pp_gen [0:encode_num-1]; //partial products has one more bit than multiplicand
    logic [a_width+b_width-1:0] pp [0:encode_num-1];
    logic [b_code_width-1:0] b_code;
    logic [a_width+b_width-1:0] pp_comp_0, pp_comp_1;

    assign b_code = {b[b_width-1], b, 1'b0};
    assign pp[0] = {{3{pp_gen[0][a_width+1]}}, pp_gen[0]};
    assign pp[1] = {{1{pp_gen[1][a_width+1]}},pp_gen[1],2'd0};
    assign pp[2] = {pp_gen[2][a_width:0],4'd0};
    assign pp_comp[0] = pp_comp_0;
    assign pp_comp[1] = {pp_comp_1[a_width+b_width-2:0], 1'b0};

    genvar i;

    generate
        for (i = 0; i < encode_num; i++) begin : pp_gen_95
            booth_encoder_simple #(
                .multiplicand_width(a_width)
            ) u_booth_encoder_55(
                .code(b_code[2*i+2:2*i]),
                .multiplicand(a),
                .pp(pp_gen[i])
            );
        end
    endgenerate

    csa_32 #(
        .width(a_width+b_width)
    ) u_csa_32_95 (
        .i0(pp[0]),
        .i1(pp[1]),
        .i2(pp[2]),
        .s(pp_comp_0),
        .c(pp_comp_1)
    );

endmodule

module pp_comp_99 #(
    parameter a_width = 9,
    parameter b_width = 9
)(
    input logic [a_width-1:0] a,
    input logic [b_width-1:0] b,
    output logic [a_width+b_width-1:0] pp_comp [0:1]
);
    localparam b_code_width = 11; //add sign bit before msb;add 0 after lsb
    localparam encode_num = 5; //number of booth encoders/partial products

    logic [a_width+1:0] pp_gen [0:encode_num-1]; //partial products has one more bit than multiplicand
    logic [a_width+b_width-1:0] pp_s1 [0:encode_num-1]; //partial products for 4-2(5-3) compressor
    logic [a_width+b_width-1:0] pp_s2 [0:2]; //partial products for 3-2 compressor
    logic [b_code_width-1:0] b_code;
    logic [a_width+b_width-1:0] pp_comp_0, pp_comp_1;

    assign b_code = {b[b_width-1], b, 1'b0};
    assign pp_s1[0] = {{7{pp_gen[0][a_width+1]}}, pp_gen[0]};
    assign pp_s1[1] = {{5{pp_gen[1][a_width+1]}},pp_gen[1],2'd0};
    assign pp_s1[2] = {{3{pp_gen[2][a_width+1]}},pp_gen[2],4'd0};
    assign pp_s1[3] = {{1{pp_gen[3][a_width+1]}},pp_gen[3],6'd0};
    assign pp_s1[4] = {pp_gen[4][a_width:0],8'd0};

    assign pp_comp[0] = pp_comp_0;
    assign pp_comp[1] = {pp_comp_1[a_width+b_width-2:0], 1'b0};

    genvar i;

    generate
        for (i = 0; i < encode_num; i++) begin : pp_gen_99
            booth_encoder_simple #(
                .multiplicand_width(a_width)
            ) u_booth_encoder_55(
                .code(b_code[2*i+2:2*i]),
                .multiplicand(a),
                .pp(pp_gen[i])
            );
        end
    endgenerate

    generate
        assign pp_s2[1][0] = 1'b0;
        assign pp_s2[2][0] = 1'b0;
        for (i=0; i<a_width+b_width; i++) begin : pp_s1_gen
            if(i==a_width+b_width-1) begin
                csa_42 #(
                    .width(1)
                )u_cas_42_99(
                    .i0(pp_s1[0][i]),
                    .i1(pp_s1[1][i]),
                    .i2(pp_s1[2][i]),
                    .i3(pp_s1[3][i]),
                    .cin(pp_s1[4][i]),
                    .sum(pp_s2[0][i]),
                    .carry(),
                    .cout()
                );
            end else begin
                csa_42 #(
                    .width(1)
                )u_cas_42_99(
                    .i0(pp_s1[0][i]),
                    .i1(pp_s1[1][i]),
                    .i2(pp_s1[2][i]),
                    .i3(pp_s1[3][i]),
                    .cin(pp_s1[4][i]),
                    .sum(pp_s2[0][i]),
                    .carry(pp_s2[1][i+1]),
                    .cout(pp_s2[2][i+1])
                );
            end 
        end
    endgenerate

    csa_32 #(
        .width(a_width+b_width)
    ) u_csa_32_99 (
        .i0(pp_s2[0]),
        .i1(pp_s2[1]),
        .i2(pp_s2[2]),
        .s(pp_comp_0),
        .c(pp_comp_1)
    );

endmodule