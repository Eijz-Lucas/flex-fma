package fpu_pkg;

    // Modes
    localparam MIXED_INT4        = 4'b0000;
    localparam MIXED_INT8        = 4'b0001;
    localparam MIXED_FP8_FP16    = 4'b0010;
    localparam MIXED_FP8_BF16    = 4'b0011;
    localparam MIXED_FP8_FP32    = 4'b0100;
    localparam MIXED_FP16_FP32   = 4'b0101;
    localparam MIXED_BF16_FP32   = 4'b0110;
    localparam MULTIPLE_FP8      = 4'b1000;
    localparam MULTIPLE_FP16     = 4'b1001;
    localparam MULTIPLE_BF16     = 4'b1010;
    localparam MULTIPLE_FP32     = 4'b1011;

    // Dtypes
    localparam INT4 = 3'd0;
    localparam INT8 = 3'd1;
    localparam FP16 = 3'd2;
    localparam FP32 = 3'd3;
    localparam INT32 = 3'd4;
    localparam FP8 = 3'd5;
    localparam BF16 = 3'd6;

    // FP8 (E5M2)
    localparam EXP_FP8           = 5;
    localparam MANT_FP8          = 2;
    localparam BIAS_FP8          = 15;

    // FP16
    localparam EXP_FP16          = 5;
    localparam MANT_FP16         = 10;
    localparam BIAS_FP16         = 15;

    // BF16
    localparam EXP_BF16          = 8;
    localparam MANT_BF16         = 7;
    localparam BIAS_BF16         = 127;

    // FP32
    localparam EXP_FP32          = 8;
    localparam MANT_FP32         = 23;
    localparam BIAS_FP32         = 127;
    
    //round mode
    localparam RM_NEAREST        = 0;
    localparam RM_TRUNC          = 1;
    localparam RM_PLUSINF        = 2;
    localparam RM_MINUSINF       = 3;

    virtual class Packing #(
        parameter PACKED_SIZE = 1,
        parameter UNPACKED_SIZE = 32
    );
        localparam VECTOR_SIZE = PACKED_SIZE * UNPACKED_SIZE;
        typedef logic [PACKED_SIZE-1:0] array_t [0:UNPACKED_SIZE-1];
        typedef logic [VECTOR_SIZE-1:0] vector_t;

        static function automatic vector_t pack (array_t arr);
            for (int i = 0; i < UNPACKED_SIZE; i++) begin
                for (int j = 0; j < PACKED_SIZE; j++) begin
                    pack[i*PACKED_SIZE+j] = arr[i][j];
                end
            end
        endfunction

        static function automatic array_t unpack (vector_t vec);
            for (int i = 0; i < UNPACKED_SIZE; i++) begin
                for (int j = 0; j < PACKED_SIZE; j++) begin
                    unpack[i][j] = vec[i*PACKED_SIZE+j];
                end
            end
        endfunction

    endclass

    `define UNUSED_VAR(x)   /* verilator lint_off GENUNNAMED */ \
                        if (1) begin \
                            /* verilator lint_off UNUSED */ \
                            wire [$bits(x)-1:0] __unused = x; \
                            /* verilator lint_on UNUSED */ \
                        end \
                        /* verilator lint_on GENUNNAMED */

endpackage
