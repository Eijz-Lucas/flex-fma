module final_adder import fpu_pkg::*; (
    input                   mix,
    input  logic [2:0]      c_dtype,
    input  logic [74:0]     addend_sum [0:1],       // 3m+6, signed

    output logic [73:0]     result,                 // 3m+5, unsigned
    output logic [3:0]      result_sign,             // the sign of the result
    output logic            int_overflow_p,
    output logic            int_overflow_n
);

    logic [74:0] result_uinv;
    logic [74:0] result_inv;

    logic [3:0] debug_overflow;

    // always @(*) begin   // for simulation only
    //     assert((|debug_overflow) == 1'b0);
    // end

    // verilator lint_off LATCH
    always_comb begin
        debug_overflow = 4'b0;
        result_sign = 4'b0;
        result = 74'b0;
        result_uinv = 'dx;
        result_inv = 'dx;
        if (mix) begin  // mixed precision
            result_uinv = addend_sum[0] + addend_sum[1];
            result_inv = ~result_uinv + 1;
            
            debug_overflow[0] = (addend_sum[0][74] == addend_sum[1][74]) && (result_uinv[74] != addend_sum[0][74]);
            
            result_sign[0] = result_uinv[74];
            result = result_sign[0]? result_inv[73:0] : result_uinv[73:0];
        
        end else begin  // mutiple precision
            
            // verilator lint_off CASEINCOMPLETE
            unique case (c_dtype)
            
                FP8: begin
                    for (int i = 0;  i < 4; i++) begin
                        result_uinv[ 19*i +: 3*MANT_FP8+6 ] = 
                            addend_sum[0][ 19*i +: 3*MANT_FP8+6 ] + addend_sum[1][ 19*i +: 3*MANT_FP8+6 ];
                        result_inv[19*i +: 3*MANT_FP8+6 ] = ~result_uinv[ 19*i +: 3*MANT_FP8+6 ] + 1;

                        debug_overflow[i] = 
                            (addend_sum[0][ (3*MANT_FP8+6)*(i+1)-1 ] == addend_sum[1][ (3*MANT_FP8+6)*(i+1)-1 ]) && 
                            (result_uinv[ (3*MANT_FP8+6)*(i+1)-1 ] != addend_sum[0][ (3*MANT_FP8+6)*(i+1)-1 ]);

                        result_sign[i] = result_uinv[ 19*i+3*MANT_FP8+6 -1 ];
                        result[ 19*i +: 3*MANT_FP8+5 ] =
                            result_sign[i]? result_inv[ 19*i +: 3*MANT_FP8+5 ] : result_uinv[ 19*i +: 3*MANT_FP8+5 ];
                    end
                end

                FP16: begin
                    for (int i = 0;  i < 2; i++) begin
                        result_uinv[ 38*i +: 3*MANT_FP16+6 ] = 
                            addend_sum[0][ 38*i +: 3*MANT_FP16+6 ] + addend_sum[1][ 38*i +: 3*MANT_FP16+6 ];
                        result_inv[ 38*i +: 3*MANT_FP16+6 ] = ~result_uinv[ 38*i +: 3*MANT_FP16+6 ] + 1;

                        debug_overflow[i] = 
                            (addend_sum[0][ (3*MANT_FP16+6)*(i+1)-1 ] == addend_sum[1][ (3*MANT_FP16+6)*(i+1)-1 ]) && 
                            (result_uinv[ (3*MANT_FP16+6)*(i+1)-1 ] != addend_sum[0][ (3*MANT_FP16+6)*(i+1)-1 ]);

                        result_sign[i] = result_uinv[ 38*i+ 3*MANT_FP16+6 -1 ];
                        result[ 38*i +: 3*MANT_FP16+5 ] =
                            result_sign[i]? result_inv[ 38*i +: 3*MANT_FP16+5 ] : result_uinv[ 38*i +: 3*MANT_FP16+5 ];
                    end
                end

                BF16: begin
                    for (int i = 0;  i < 2; i++) begin
                        result_uinv[ 38*i +: 3*MANT_BF16+6 ] = 
                            addend_sum[0][ 38*i +: 3*MANT_BF16+6 ] + addend_sum[1][ 38*i +: 3*MANT_BF16+6 ];
                        result_inv[ 38*i +: 3*MANT_BF16+6 ] = ~result_uinv[ 38*i +: 3*MANT_BF16+6 ] + 1;

                        debug_overflow[i] = 
                            (addend_sum[0][ (3*MANT_BF16+6)*(i+1)-1 ] == addend_sum[1][ (3*MANT_BF16+6)*(i+1)-1 ]) && 
                            (result_uinv[ (3*MANT_BF16+6)*(i+1)-1 ] != addend_sum[0][ (3*MANT_BF16+6)*(i+1)-1 ]);

                        result_sign[i] = result_uinv[ 38*i+ 3*MANT_BF16+6 -1 ];
                        result[ 38*i +: 3*MANT_BF16+5 ] =
                            result_sign[i]? result_inv[ 38*i +: 3*MANT_BF16+5 ] : result_uinv[ 38*i +: 3*MANT_BF16+5 ];
                    end
                end

                FP32: begin
                    result_uinv[ 3*MANT_FP32+5 : 0 ] = 
                        addend_sum[0][ 3*MANT_FP32+5 : 0 ] + addend_sum[1][ 3*MANT_FP32+5 : 0 ];
                    result_inv[ 3*MANT_FP32+5 : 0 ] = ~result_uinv[ 3*MANT_FP32+5 : 0 ] + 1;

                    debug_overflow[0] = 
                        (addend_sum[0][ 3*MANT_FP32+5 ] == addend_sum[1][ 3*MANT_FP32+5 ]) && 
                        (result_uinv[ 3*MANT_FP32+5 ] != addend_sum[0][ 3*MANT_FP32+5 ]);

                    result_sign[0] = result_uinv[ 3*MANT_FP32+5 ];
                    result[ 3*MANT_FP32+4 : 0 ] =
                        result_sign[0]? result_inv[ 3*MANT_FP32+4 : 0 ] : result_uinv[ 3*MANT_FP32+4 : 0 ];
                end

                INT32: begin
                    debug_overflow = 4'dx;
                    result_sign = 4'dx;
                    result = addend_sum[0][31:0] + addend_sum[1][31:0];
                end

                default: begin
                    debug_overflow = 4'dx;
                    result_sign = 4'dx;
                    result = 74'dx;
                end

            endcase
            // verilator lint_on CASEINCOMPLETE
            
        end
    end
    // verilator lint_on LATCH

    assign int_overflow_n = (c_dtype == INT32) && (addend_sum[0][31]) && (addend_sum[1][31]) && (~result[31]);
    assign int_overflow_p = (c_dtype == INT32) && (~addend_sum[0][31]) && (~addend_sum[1][31]) && (result[31]);

endmodule
