# Flex-FMA (Flexible Precision Fused Multiply-Add)

A **synthesizable, pipelined, multi-precision fused multiply-add (FMA)** implementation written in **SystemVerilog**.

This project provides a **flexible arithmetic building block** that supports **multiple floating-point and integer formats**, making it suitable for **AI accelerators, vector processors, and custom compute datapaths**.

---

## Introduction

This project implements a **synthesizable multi-precision FMA (Fused Multiply-Add)** in SystemVerilog.

Compared to traditional single-precision FMA units, Flex-FMA supports **multiple precision formats and mixed-precision computation**, with a strong focus on **hardware reuse and scalability**.

It is designed as:

* A **flexible reference RTL implementation**
* A **reusable compute primitive for accelerators**
* A **hardware-efficient datapath design**

---

## 简介

这是一个使用 **SystemVerilog** 编写的、**可综合的多精度 FMA（Fused Multiply-Add）** RTL 实现。

相比传统单一精度 FMA，该设计支持 **多种精度模式与混合精度计算**，并针对硬件复用与可扩展性进行了优化。

本项目主要定位为：

* **多精度参考 RTL 实现**
* **AI 加速器通用计算单元**
* **高硬件复用率的算术设计**

---

## Overview

* **Operation**: `result = a * b + c`
* **Language**: SystemVerilog
* **Pipeline**: 4-stage pipeline
* **Multipul Modes**: Support standard mode and mixed-precision mode. mode dynamic switching
* **Interface**: valid-ready handshake with backpressure

---

## Supported Precision Modes

### Standard Modes

* FP32
* FP16
* BF16

### Mixed Precision Modes

* INT4 / INT8 → INT32 accumulation
* FP8 × FP8 → FP16 accumulation
* FP8 × FP8 → BF16 accumulation
* FP16 × FP16 → FP32 accumulation
* BF16 × BF16 → FP32 accumulation

### Mode Encoding

```verilog
// Precision mode parameters
parameter MIXED_INT4        = 4'd0;   // INT4 x INT4 -> INT32
parameter MIXED_INT8        = 4'd1;   // INT8 x INT8 -> INT32
parameter MIXED_FP8_FP16    = 4'd2;   // FP8 x FP8 -> FP16
parameter MIXED_FP8_BF16    = 4'd3;   // FP8 x FP8 -> BF16
parameter MIXED_FP8_FP32    = 4'd4;   // FP8 x FP8 -> FP32
parameter MIXED_FP16_FP32   = 4'd5;   // FP16 x FP16 -> FP32
parameter MIXED_BF16_FP32   = 4'd6;   // BF16 x BF16 -> FP32
parameter STANDARD_FP16     = 4'd7;   // FP16 x FP16 -> FP16
parameter STANDARD_BF16     = 4'd8;   // BF16 x BF16 -> BF16
parameter STANDARD_FP32     = 4'd9;   // FP32 x FP32 -> FP32
```
---

## Microarchitecture Highlights

### Hardware Reuse

* Shared **multiplier**
* Shared **barrel shifter**
* Shared **leading zero detector (LZD)**

This significantly reduces area while maintaining performance.

---

### Pipeline Architecture

FlexFMA adopts a **four-stage pipeline design** and supports the standard valid-ready handshake protocol, Backpressure is including:

| Stage | Function |
|-------|----------|
| S1 | Input Decode & Shift Amount Compute & Multiply|
| S2 | Pruduct Add & Align |
| S3 | Addend Add & Leading Zero Detect |
| S4 | Normalize & Round |

---

## Rounding

| Mode | Status | Description |
|------|--------|-------------|
| RM_TRUNC | ✅ Supported | Truancate to zero |
| RM_ODD | ✅ Supported | Round to Odd |
| RTP/RTN/RNA | 🔧 Extensible | Can be extended based on GRS | 

> Full **GRS (Guard / Round / Sticky)** bits are preserved internally

---

## Timing Graph

```
Cycle:  1    2    3    4    5    6    7    8    9
        |    |    |    |    |    |    |    |    |
valid_in  ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____
ready_in  ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
a,b,c     ---->[D0]->[D1]->[D2]->[D3]------------
valid_out ________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾
ready_out ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
result    ------------------------>[R0]->[R1]->..
```

Latency: fixed 4 cycles(from valid_in to valid_out)

---
## Verification

* High-precision reference model (FP32 / INT32)
* Compute → downcast → compare
* Covers mixed-precision scenarios

---

## Tool Versions

```
Verilator 5.042
cocotb 2.0.0
```

---

## License

Apache License 2.0