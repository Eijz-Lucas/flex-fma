from ml_dtypes import bfloat16, float8_e5m2fnuz, int4
import numpy as np
import random
from enum import Enum
from cocotb.types import LogicArray, Range
from dataclasses import dataclass
import json
from .fp_utils import *

class fma_test_mode(Enum):
    standard_fp32 = 0
    standard_tf32 = 1
    standard_fp16 = 2
    standard_bf16 = 3
    mixed_fp16_fp32 = 4
    mixed_fp16_tf32 = 5
    mixed_bf16_fp32 = 6
    mixed_bf16_tf32 = 7
    mixed_fp8_fp16 = 8
    mixed_fp8_bf16 = 9
    mixed_fp8_fp32 = 10
    mixed_fp8_tf32 = 11
    mixed_int4_int32 = 12
    mixed_int8_int32 = 13

def random_int(dtype : Union[str, type], seed : Optional[int]):
    """
    Generate a random int value
    
    Parameters
    ---
    dtype: str or type
        Support int4, int8, int32
    seed: int or None
    
    Returns
    ---
    int value 
    """
    if dtype == "int32" | dtype == np.int32:
        return np.uint32(random.randint(0, 0xffff_ffff)).view(np.int32)
    elif dtype == "int8" | dtype == np.int8:
        return np.uint8(random.randint(0, 0xff)).view(np.int32)
    elif dtype == "int4" | dtype == int4:
        return np.uint8(random.randint(0, 0xf)).view(int4)
    else:
        raise TypeError(f"Unsupported type {dtype}") 

@dataclass
class fma_test_data:
    a : list = None
    b : list = None
    c : list = None
    mode : fma_test_mode = None
    result_dut : list = None
    result_true : list = None
    a_logic : LogicArray = None
    b_logic : LogicArray = None
    c_logic : LogicArray = None
    mode_logic : LogicArray = None
    result_dut_logic : LogicArray = None
    result_true_logic : LogicArray = None
    ulp_error : list = None

    @staticmethod
    def parse_mode(mode:fma_test_mode):
        # Determine dtypes based on mode
        if mode == fma_test_mode.standard_bf16:
            ab_dtype, c_dtype, ab_num, c_num = "bf16", "bf16", 2, 2
        elif mode == fma_test_mode.standard_fp16:
            ab_dtype, c_dtype, ab_num, c_num = "fp16", "fp16", 2, 2
        elif mode == fma_test_mode.standard_fp32:
            ab_dtype, c_dtype, ab_num, c_num = "fp32", "fp32", 1, 1
        elif mode == fma_test_mode.standard_tf32:
            ab_dtype, c_dtype, ab_num, c_num = "tf32", "tf32", 1, 1
        elif mode == fma_test_mode.mixed_fp8_bf16:
            ab_dtype, c_dtype, ab_num, c_num = "fp8", "bf16", 4, 1
        elif mode == fma_test_mode.mixed_fp8_fp16:
            ab_dtype, c_dtype, ab_num, c_num = "fp8", "fp16", 4, 1
        elif mode == fma_test_mode.mixed_fp8_fp32:
            ab_dtype, c_dtype, ab_num, c_num = "fp8", "fp32", 4, 1
        elif mode == fma_test_mode.mixed_fp8_tf32:
            ab_dtype, c_dtype, ab_num, c_num = "fp8", "tf32", 4, 1
        elif mode == fma_test_mode.mixed_int4_int32:
            ab_dtype, c_dtype, ab_num, c_num = "int4", "int32", 8, 1
        elif mode == fma_test_mode.mixed_int8_int32:
            ab_dtype, c_dtype, ab_num, c_num = "int8", "int32", 4, 1
        else:
            raise ValueError(f"Unsupported mode: {mode}")   
        return ab_dtype, c_dtype, ab_num, c_num

    def gen_random_fma_test_data(self, mode:fma_test_mode, seed:Optional[int]=None, special_value_prob:float = 0.05):
        self.mode = mode
        self.mode_logic = LogicArray(mode.value, Range(3, 'downto', 0))
        ab_dtype, c_dtype, ab_num, c_num = self.parse_mode(mode)
        # Generate random values
        self.a = [random_fp(ab_dtype, seed, special_value_prob) if 'int' not in ab_dtype else random_int(ab_dtype, seed) for _ in range(ab_num)]
        self.b = [random_fp(ab_dtype, seed, special_value_prob) if 'int' not in ab_dtype else random_int(ab_dtype, seed) for _ in range(ab_num)]
        self.c = [random_fp(c_dtype, seed, special_value_prob) if 'int' not in c_dtype else random_int(c_dtype, seed) for _ in range(c_num)]

        # Pack to 32-bit logic
        self.a_logic = self._pack_to_32bit(self.a, ab_dtype)
        self.b_logic = self._pack_to_32bit(self.b, ab_dtype)
        self.c_logic = self._pack_to_32bit(self.c, c_dtype)

    def parse_result(self, mode:fma_test_mode):
        ab_dtype, c_dtype, ab_num, c_num = self.parse_mode(mode)
        self.result_dut = self._unpack_from_32bit(self.result_dut_logic, c_dtype, c_num)

    def cal_reference_result(self, mode:fma_test_mode):
        ab_dtype, c_dtype, ab_num, c_num = self.parse_mode(mode)
        self.result_true = []
        if c_num != 1:
            for i in range(ab_num):
                if 'int' in ab_dtype:
                    res = int(self.a[i]) * int(self.b[i]) + int(self.c[i])
                else:
                    res = float(self.a[i]) * float(self.b[i]) + float(self.c[i])
                self.result_true.append(res)
        else:
            res = 0
            for i in range(ab_num):
                if 'int' in ab_dtype:
                    res += int(self.a[i]) * int(self.b[i])
                else:
                    res += float(self.a[i]) * float(self.b[i])
            self.result_true.append(res + (int(self.c[0]) if 'int' in c_dtype else float(self.c[0])))
        self.result_true_logic = self._pack_to_32bit(self.result_true, c_dtype)

    def cal_ulp_error(self):
        self.ulp_error = [ulp_error(self.result_dut[i], self.result_true[i]) for i in range(len(self.result_dut))]

    def _pack_to_32bit(self, values, dtype):
        bits = 0
        if dtype == "bf16" or dtype == "fp16":
            for i, v in enumerate(values):
                bits |= (int(fp_to_logic(v, dtype).to_unsigned()) << (i * 16))
        elif dtype == "fp8":
            for i, v in enumerate(values):
                bits |= (int(fp_to_logic(v, dtype).to_unsigned()) << (i * 8))
        elif dtype == "fp32" or dtype == "tf32":
            bits = int(fp_to_logic(values[0], dtype).to_unsigned())
        elif dtype == "int32":
            bits = int(values[0]) & 0xffffffff
        elif dtype == "int8":
            for i, v in enumerate(values):
                bits |= ((int(v) & 0xff) << (i * 8))
        elif dtype == "int4":
            for i, v in enumerate(values):
                bits |= ((int(v) & 0xf) << (i * 4))
        return LogicArray(bits, Range(31, 'downto', 0))

    def _unpack_from_32bit(self, logic_val, dtype, num):
        bits = logic_val.to_unsigned()
        values = []
        if dtype == "bf16" or dtype == "fp16":
            for i in range(num):
                val_bits = (bits >> (i * 16)) & 0xffff
                values.append(logic_to_fp(LogicArray(val_bits, Range(15, 'downto', 0)), dtype))
        elif dtype == "fp32" or dtype == "tf32":
            values.append(logic_to_fp(logic_val, dtype))
        elif dtype == "int32":
            values.append(np.int32(bits & 0xffffffff))
        return values