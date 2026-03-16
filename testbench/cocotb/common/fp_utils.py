from ml_dtypes import bfloat16, float8_e5m2fnuz
import numpy as np
import random
from enum import Enum
from cocotb.types import LogicArray
from dataclasses import dataclass
import json
from typing import Union, Optional

class BF16_special_value(Enum):
    INF_P = np.uint16(0x7f80).view(bfloat16)
    INF_N = np.uint16(0xff80).view(bfloat16)
    NaN = np.uint16(0xffff).view(bfloat16)
    SUB = np.uint16(0x0001).view(bfloat16)
    MAX_P = np.uint16(0x7f7f).view(bfloat16)
    MAX_N = np.uint16(0xff7f).view(bfloat16)
    MIN_P = np.uint16(0x0080).view(bfloat16)
    MIN_N = np.uint16(0x8080).view(bfloat16)
    ZERO_P = np.uint16(0x0000).view(bfloat16)
    ZERO_N = np.uint16(0x8000).view(bfloat16)

class FP32_special_value(Enum):
    INF_P = np.uint32(0x7f80_0000).view(np.float32)
    INF_N = np.uint32(0xff80_0000).view(np.float32)
    NaN = np.uint32(0xffff_ffff).view(np.float32)
    SUB = np.uint32(0x0000_0001).view(np.float32)
    MAX_P = np.uint32(0x7f7f_ffff).view(np.float32)
    MAX_N = np.uint32(0xff7f_ffff).view(np.float32)
    MIN_P = np.uint32(0x0080_0000).view(np.float32)
    MIN_N = np.uint32(0x8080_0000).view(np.float32)
    ZERO_P = np.uint32(0x0000_0000).view(np.float32)
    ZERO_N = np.uint32(0x8000_0000).view(np.float32)
    
    
class TF32_special_value(Enum):
    INF_P = FP32_special_value.INF_P.value
    INF_N = FP32_special_value.INF_N.value
    NaN = np.uint32(0xffff_e000).view(np.float32)
    SUB = np.uint32(0x0000_2000).view(np.float32)
    MAX_P = np.uint32(0x7f7f_e000).view(np.float32)
    MAX_N = np.uint32(0xff7f_e000).view(np.float32)
    MIN_P = np.uint32(0x0000_2000).view(np.float32)
    MIN_N = np.uint32(0x8000_2000).view(np.float32)
    ZERO_P = np.uint32(0x0000_0000).view(np.float32)
    ZERO_N = np.uint32(0x8000_0000).view(np.float32)

class FP16_special_value(Enum):
    INF_P = np.uint16(0x7c00).view(np.float16)
    INF_N = np.uint16(0xfc00).view(np.float16)
    NaN = np.uint16(0xffff).view(np.float16)
    SUB = np.uint16(0x0001).view(np.float16)
    MAX_P = np.uint16(0x7bff).view(np.float16)
    MAX_N = np.uint16(0xfbff).view(np.float16)
    MIN_P = np.uint16(0x0001).view(np.float16)
    MIN_N = np.uint16(0x8001).view(np.float16)
    ZERO_P = np.uint16(0x0000).view(np.float16)
    ZERO_N = np.uint16(0x8000).view(np.float16)

class FP8_special_value(Enum):
    NaN = np.uint8(0x80).view(float8_e5m2fnuz)
    SUB = np.uint8(0x01).view(float8_e5m2fnuz)
    MAX_P = np.uint8(0x7f).view(float8_e5m2fnuz)
    MAX_N = np.uint8(0xff).view(float8_e5m2fnuz)
    MIN_P = np.uint8(0x01).view(float8_e5m2fnuz)
    MIN_N = np.uint8(0x81).view(float8_e5m2fnuz)
    ZERO_P = np.uint8(0x00).view(float8_e5m2fnuz)
    
def is_sub(x, dtype="auto") -> bool:
    """
    Judge wheather input x is subnormal or not
    
    Parameters
    ----------
    x : numpy scalar
    
    Returns
    -------
    bool
    """
    if dtype == "auto":
        dtype = x.dtype
    
    if dtype == "tf32" or dtype == np.float32 or dtype == "fp32" :
        return (x.view(np.uint32) >> 23) & 0xFF == 0
    if dtype == np.dtype("bfloat16") or dtype == "bf16":
        return (x.view(np.uint16) >> 7) & 0xFF == 0
    if dtype == np.float16 or dtype == "fp16":
        return (x.view(np.uint16) >> 10) & 0x1F == 0
    if dtype == np.dtype("float8_e5m2fnuz") or dtype == "fp8":
        return (x.view(np.uint16) >> 2) & 0x1F == 0 
        
def quantize_to_tf32(x: np.float32) -> np.float32:
    """
    Quantize fp32 to TF32 (truncate mantissa to 10 bits)
    """
    bits = x.view(np.uint32)

    # keep sign(1) + exponent(8) + mantissa(10)
    mask = np.uint32(0xFFFFE000)

    tf32_bits = bits & mask
    return tf32_bits.view(np.float32)

def _float_to_ordered_int(bits: int, total_bits: int) -> int:
    sign_mask = 1 << (total_bits - 1)
    full_mask = (1 << total_bits) - 1

    if bits & sign_mask:
        return (~bits) & full_mask
    return bits

def ulp_error(a, b, dtype="auto") -> int:
    """
    Calculate ULP error between two floating point numbers.
    Supports bf16 / fp16 / tf32 / fp32.

    Parameters
    ----------
    a : numpy scalar
    b : numpy scalar
    dtype : data type of a&b

    Returns
    -------
    int
        ULP error between a and b
    """

    if dtype == "auto":
        dtype = a.dtype

    # -------- tf32 --------
    if dtype == "tf32":
        a = quantize_to_tf32(np.float32(a))
        b = quantize_to_tf32(np.float32(b))

        a_bits = int(a.view(np.uint32)) >> 13
        b_bits = int(b.view(np.uint32)) >> 13

        total_bits = 19

    # -------- fp32 --------
    elif dtype == np.float32 or dtype == "fp32":
        a_bits = int(a.view(np.uint32))
        b_bits = int(b.view(np.uint32))
        total_bits = 32

    # -------- fp16 --------
    elif dtype == np.float16 or dtype == "fp16":
        a_bits = int(a.view(np.uint16))
        b_bits = int(b.view(np.uint16))
        total_bits = 16

    # -------- bf16 --------
    elif dtype == np.dtype("bfloat16") or dtype == "bf16":
        a_bits = int(a.view(np.uint16))
        b_bits = int(b.view(np.uint16))
        total_bits = 16
    
    # -------- int32 --------
    elif dtype == np.uint32 or dtype == np.int32 or dtype == "int32":
        a_bits = int(a.view(np.uint32))
        b_bits = int(b.view(np.uint32))
        total_bits = 32

    else:
        raise TypeError(f"Unsupported dtype: {dtype}")

    # special cases
    if np.isnan(a) and np.isnan(b):
        return 0
    if np.isinf(a) and np.isnan(b):
        return 0
    if np.isnan(a) and np.isinf(b):
        return 0
    a_ord = _float_to_ordered_int(a_bits, total_bits)
    b_ord = _float_to_ordered_int(b_bits, total_bits)

    return abs(a_ord - b_ord)

def fp_to_logic(x, dtype="auto") -> LogicArray:
    """
    conver floatpoint to logic

    Parameters
    ----------
    x : numpy scalar
    dtype : data type of x

    Returns
    -------
    LogicArray
        LogicArray for cocotb
    """
    if dtype == "auto":
        dtype = x.dtype
    return LogicArray.from_bytes(x.tobytes(), byteorder='little')

def logic_to_fp(x: LogicArray, dtype="auto"):
    """
    conver LogicArray to floatpoint

    Parameters
    ----------
    x : LogicArray
    dtype : data type of output

    Returns
    -------
    numpy scalar
    """
    if dtype == "auto":
        dtype = x.dtype
    if dtype == "tf32" or dtype == np.float32 or dtype == "fp32" :
        return np.uint32(x.to_unsigned() & 0xffff_ffff).view(np.float32)
    elif dtype == np.dtype("bfloat16") or dtype == "bf16":
        return np.uint16(x.to_unsigned() & 0xffff).view(bfloat16)
    elif dtype == np.float16 or dtype == "fp16":
        return np.uint16(x.to_unsigned() & 0xffff).view(np.float16)
    elif dtype == np.dtype("float8_e5m2fnuz") or dtype == "fp8":
        return np.uint8(x.to_unsigned() & 0xff).view(float8_e5m2fnuz)
    else:
        raise TypeError(f"Unsupported dtype: {dtype}")
        
    
def random_fp(
    dtype : Union[str, type],
    seed : Optional[int],
    special_values_prob : float=0.05
):
    """
    Generate a random fp value

    Parameters
    ---
    dtype : str or type
        support fp32, tf32, fp16, bf16, fp8_e5m2fnuz
    seed : int or None
        Optional random seed for reproducibility.
    special_values_prob : float
        Probability to generate a special value (inf, -inf, NaN, subnormal value, max positive value, max negetive value, min positive value, min negetive value, zero).

    Returns
    ---
    numpy scalar
    """
    if seed is not None:
        random.seed(seed)
        np.random.seed(seed)

    # Decide category
    r = random.random()

    if r < special_values_prob:
        # Generate special values: inf, -inf, NaN
        if dtype == "tf32":
            return(random.choice(list(TF32_special_value)).value)
        elif dtype == "fp32" or dtype == np.float32:
            return(random.choice(list(FP32_special_value)).value)
        elif dtype == "fp16" or dtype == np.float16:
            return(random.choice(list(FP16_special_value)).value)
        elif dtype == "bf16" or dtype == np.dtype("bfloat16"):
            return(random.choice(list(BF16_special_value)).value)
        elif dtype == "fp8" or dtype == np.dtype("float8_e5m2fnuz"):
            return(random.choice(list(FP8_special_value)).value)
        else:
            raise TypeError(f"Unsupported dtype: {dtype}")
    else:
        sign = random.randint(0,1)
        if dtype == "tf32":
            exp = random.randint(0, 0xfe)
            mant = random.randint(0, 0x3ff)
            return np.uint32((sign << 31) | (exp << 23) | (mant << 13)).view(np.float32)
        elif dtype == "fp32" or dtype == np.float32:
            exp = random.randint(0, 0xfe)
            mant = random.randint(0, 0x7fff_ff)
            return np.uint32((sign << 31) | (exp << 23) | mant).view(np.float32)
        elif dtype == "fp16" or dtype == np.float16:
            exp = random.randint(0, 0x1e)
            mant = random.randint(0, 0x3ff)
            return np.uint16((sign << 15) | (exp << 10) | mant).view(np.float16)
        elif dtype == "bf16" or dtype == np.dtype("bfloat16"):
            exp = random.randint(0, 0xfe)
            mant = random.randint(0, 0x7f)
            return np.uint16((sign << 15) | (exp << 7) | mant).view(bfloat16)
        elif dtype == "fp8" or dtype == np.dtype("float8_e5m2fnuz"):
            exp = random.randint(0, 0x1e)
            mant = random.randint(0, 0x3)
            return np.uint8((sign << 7) | (exp << 2) | mant).view(float8_e5m2fnuz)
        else:
            raise TypeError(f"Unsupported dtype: {dtype}")

if __name__ == "__main__":
    special_value_list = [BF16_special_value, FP32_special_value, TF32_special_value, FP16_special_value, FP8_special_value]
    for type in special_value_list:
        for member in type:
            print(member)
            print(member.value)