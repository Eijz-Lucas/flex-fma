module csa_42 #(
    parameter width = 4
)(
    input logic [width-1:0] i0,
    input logic [width-1:0] i1,
    input logic [width-1:0] i2,
    input logic [width-1:0] i3,
    input logic cin,
    
    output logic [width-1:0] sum,
    output logic [width-1:0] carry,
    output logic cout
);

logic [width-1:0] carry_0, sum_0, carry_1, sum_1;

genvar i;
generate
    for (i = 0; i < width; i++) begin : csa_4_2_gen
        if(i == 0) begin
            assign sum_0[i] = sum_1[i] ^ i0[i] ^ cin;
            assign carry_0[i] = (sum_1[i] & i0[i]) | (i0[i] & cin) | (cin & sum_1[i]);
            assign sum_1[i] = i1[i] ^ i2[i] ^ i3[i];
            assign carry_1[i] = (i1[i] & i2[i]) | (i2[i] & i3[i]) | (i3[i] & i1[i]);
        end else begin
            assign sum_0[i] = sum_1[i] ^ i0[i] ^ carry_1[i-1];
            assign carry_0[i] = (sum_1[i] & i0[i]) | (i0[i] & carry_1[i-1]) | (carry_1[i-1] & sum_1[i]);
            assign sum_1[i] = i1[i] ^ i2[i] ^ i3[i];
            assign carry_1[i] = (i1[i] & i2[i]) | (i2[i] & i3[i]) | (i3[i] & i1[i]);
        end
    end
endgenerate

assign sum = sum_0;
assign carry = carry_0;
assign cout = carry_1[width-1];

endmodule