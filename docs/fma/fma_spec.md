# FMA specification

支持的模式

删除 MIXED_FP8_FP32(aligner桶形移位器开销较大)
```verilog
    // mode
    parameter MIXED_INT4 = 4'd0;
    parameter MIXED_INT8 = 4'd1;
    parameter MIXED_FP8_FP16 = 4'd2;
    parameter MIXED_FP8_BF16 = 4'd3;
    parameter MIXED_FP8_FP32 = 4'd4;
    parameter MIXED_FP16_FP32 = 4'd5;
    parameter MIXED_BF16_FP32 = 4'd6;
    parameter STANDARD_FP16 = 4'd7;
    parameter STANDARD_BF16 = 4'd8;
    parameter STANDARD_FP32 = 4'd9;

    //round mode
    parameter RM_TRUNC = 0;
    parameter RM_ODD = 1;
```

**关于product aligner**: 在mixed fp16/bf16 fp32模式下，4:2压缩器的carry和sum输入到aligner，在mixed fp8 fp16/bf16/fp32模式下，四个小乘法器的结果输入到aligner

这2中情况下aligner的width和depth分别是
| width | depth |
|-------|-------|
|50*2|log2(50)=6|
|24*3|log2(24)=5|

product aligner
```verilog
     M: width of addend's mantissa,  m: width of multipliers'/mulitplicands' mantissa, @ means carry in    
     --------------------------------------------------------------------------------------------------------------
                                     Multiplicants and Multipliers are FP8(E5M2)
     --------------------------------------------------------------------------------------------------------------
     mant_anchor:                  ##.##### 6 ####### 
     mant_prod1:                   |                                                                      ##.##### 6 #######
     mant_prod2:                   |                                                                      ##.##### 6 #######
     mant_prod3:                   |                                                                      ##.##### 6 #######
     mant_a_lshift:  #.## M+1 ###GRS                                                                      |
     mant_a_rshift:  |             |                                                                  GR@@#.## M+1 #########...#
     prod_sft_range  |             |<---------------------------------------- (2M+4) ----------------------------------------->|
     a_sft_range:    |<-------------------------------------- (3M+7) --------------------------------------------------------->| 

     --------------------------------------------------------------------------------------------------------------
                                     Multiplicants and Multipliers are FP16/BF16
     --------------------------------------------------------------------------------------------------------------
     mant_anchor:                      ##.######## (2m+2) ##########
     mant_prod:                        |                                                        ##.######## (2m+2) ##########
     mant_a_lshift:  #.### (M+1) ####GRS                                                        
     mant_a_rshift:  |                 |                                                     GR@#.######### (M+1) ############
     prod_sft_range: |                 |<------------------------------------ (2M+4) --------------------------------------->|
     a_sft_range:    |<-------------------------------------- (3M+6) ------------------------------------------------------->|
```

addend aligner
```verilog
    ---------------------------------------------------------------------------------------------------
                              #: normal bit, G: guard bit, S: sticky bit
    ---------------------------------------------------------------------------------------------------
    mant_product:                          ##.############# (2m+2) ###############                       
    mant_a:                                 #.##### (m+1) ####                   |
    mant_a_lshift:     #.##### (m+1) ####GGS                                     |
    mant_a_rshift:     |                   |                                     #.##### (m+1) ####
    mant_a_shiftstop:  |                   |                                     |#.##### (m+1) ####     shift stop!
    offset:            |<----- (m+4) ----->|                                     |                 |
    mant_a_range:      |<----------------------- (3m+5) ------------------------>|                 |
    shift_out:                                                                    |<---- (m+1)---->|
                                                                                   for sticky bits
```
**关于adder tree**
向右对齐，紧凑排布，在addedn adder中截取相应的段落

**关于addend adder**
向右对齐，紧凑排布，在normalizer截取相应的段落 
```verilog
standard fp32
|********************75********************| 1bit for sign
|-------------|************48**************|

standard fp16
|----|********36*******|0|********36*******| 0 for carry in
|---------|*****22*****|------|*****22*****|

standard bf16
|--------------|*****27*****|0|*****27*****| 0 for carry in
|------------------|***16***|-----|***16***|

mixed
|********************76********************|
|---------------|********50/24/18**********|
```

**关于lzc**

lzc需要注意从紧凑排布的输入中提取对应的segment，摆放在合适的位置，例如

```
standard fp16
|----|********36********|********36********|

standard bf16
|----|*****27******00000|*****27******00000|
```

**关于Normalizer**

Normalizer由2个fp16/bf16 normalizer和1个fp32 normalizer组成，fp16/bf16 normalizer可以考虑一下硬件复用？fp16/bf16 normalizer和fp32 normalizer之间不考虑硬件复用
