# HAP项目 - CPU+NPU异构加速器

## 项目概述
HAP是一个CPU+NPU异构加速器项目，旨在提供高性能的混合精度计算能力。

## FMA模块 (Fused Multiply-Add)

### 位置
`rtl/fma/`

### 架构设计
- **流水线级数**: 4级流水线
- **顶层模块**: `fma_top.sv`
- **接口**: 支持valid-ready握手协议

### 支持的计算模式

#### 固定精度模式 (Standard Mode)
SIMD操作，a、b、c精度相同，结果数量 = 32 / 位宽

- **FP32**: `MULTIPLE_FP32` (mode=4'b1011) - 1组FMA: r = a * b + c
- **TF32**: 1组FMA: r = a * b + c
- **BF16**: `MULTIPLE_BF16` (mode=4'b1010) - 2组FMA: r[0] = a[0] * b[0] + c[0], r[1] = a[1] * b[1] + c[1]
- **FP16**: `MULTIPLE_FP16` (mode=4'b1001) - 2组FMA: r[0] = a[0] * b[0] + c[0], r[1] = a[1] * b[1] + c[1]

#### 混合精度模式 (Mixed Mode)
a、b精度相同(低精度)，c为高精度且只有1个，结果数量为1，ab数量 = 32 / ab位宽

- **FP8 + BF16**: `MIXED_FP8_BF16` (mode=4'b0011) - r = a[0]*b[0] + a[1]*b[1] + a[2]*b[2] + a[3]*b[3] + c
- **FP8 + FP16**: `MIXED_FP8_FP16` (mode=4'b0010) - r = a[0]*b[0] + a[1]*b[1] + a[2]*b[2] + a[3]*b[3] + c
- **INT4 + INT32**: `MIXED_INT4` (mode=4'b0000) - r = a[0]*b[0] + ... + a[7]*b[7] + c
- **INT8 + INT32**: `MIXED_INT8` (mode=4'b0001) - r = a[0]*b[0] + a[1]*b[1] + a[2]*b[2] + a[3]*b[3] + c

### 模块组成
- `extractor.sv`: 输入数据提取和解析
- `booth_mul/`: Booth编码乘法器
- `aligner/`: 对齐模块
- `adder_tree.sv`: 加法树
- `addend_adder.sv`: 加数加法器
- `final_adder.sv`: 最终加法器
- `lza/`: 前导零预测
- `normalizer.sv`: 归一化模块
- `pipe_register.sv`: 流水线寄存器
- `fpu_pkg.sv`: 包定义文件

### 验证环境
- **框架**: CocoTB (Python-based)
- **位置**: `testbench/cocotb/fma_top/`
- **工具函数**: `testbench/cocotb/common/fma_utils.py`
