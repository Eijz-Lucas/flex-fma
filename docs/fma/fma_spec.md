# FMA specification

支持的模式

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
|44*2|log2(44)=6|
|24*3|log2(24)=5|

**关于addend adder**
```
向右对齐，紧凑排布，在normalizer截取相应的段落 
standard fp32
|********************75********************|
|-------------|************48**************|

standard fp16
|----|********36********|********36********|
|----------|*****22*****|-----|*****22*****|

standard bf16
|--------------|*****27******|*****27******|
|-------------------|***16***|----|***16***|

mixed
|********************75********************|
|---------------|********24/44/32**********|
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
