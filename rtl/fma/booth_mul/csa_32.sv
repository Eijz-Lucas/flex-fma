module csa_32 #(
    parameter width = 4
)(
    input logic [width-1:0] i0,
    input logic [width-1:0] i1,
    input logic [width-1:0] i2,
    output logic [width-1:0] s,
    output logic [width-1:0] c
);

genvar i;
generate
    for (i = 0; i < width; i++) begin : csa_3_2_gen
        assign s[i] = i0[i] ^ i1[i] ^ i2[i];
        assign c[i] = (i0[i] & i1[i]) | (i1[i] & i2[i]) | (i2[i] & i0[i]);
    end
endgenerate

endmodule