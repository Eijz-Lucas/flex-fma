module booth_encoder#(
    parameter multiplicand_width = 5
)(
    input logic [2:0] code,
    input logic [multiplicand_width-1:0] multiplicand,
    output logic sel_sign,
    output logic e,
    output logic [multiplicand_width:0] pp
);

    logic sel_xnor;
    logic sel_1x;
    logic sel_2x;
    logic [multiplicand_width-1:0] pp_inv;

    assign sel_1x  =(^code[1:0]);
    assign sel_xnor =~(^code[2:1]);
    assign sel_2x  =~(sel_1x | sel_xnor);
    assign sel_sign= code[2];
    assign pp_inv = (sel_sign == 1'b0) ? multiplicand : ~multiplicand;
    assign pp = {1'b0, pp_inv} & {(multiplicand_width+1){sel_2x}} | 
                {pp_inv, 1'b0} & {(multiplicand_width+1){sel_1x}} |
                {(multiplicand_width+1){1'b0}};
endmodule

module booth_encoder_simple#(
    parameter multiplicand_width = 5
)(
    input logic [2:0] code,
    input logic [multiplicand_width-1:0] multiplicand,
    output logic [multiplicand_width+1:0] pp
);

    logic [multiplicand_width:0] pp_inv;
    logic sel_1x;
    logic sel_2x;
    logic sel_xnor;
    logic sel_sign;
    assign sel_1x  =(^code[1:0]);
    assign sel_xnor =~(^code[2:1]);
    assign sel_2x  =~(sel_1x | sel_xnor);
    assign sel_sign= code[2];

    assign pp_inv = (sel_sign == 1'b0) ? {multiplicand[multiplicand_width-1], multiplicand} : ~{multiplicand[multiplicand_width-1], multiplicand}+1'b1;
    assign pp = {pp_inv[multiplicand_width], pp_inv} & {(multiplicand_width+2){sel_1x}} | 
                {pp_inv[multiplicand_width:0], 1'b0} & {(multiplicand_width+2){sel_2x}} |
                {(multiplicand_width+2){1'b0}};

endmodule