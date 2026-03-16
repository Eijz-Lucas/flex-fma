import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge
from cocotb.types import LogicArray, Range
import sys
import json
sys.path.append('../common')
from ..common.fma_utils import *

class Driver:
    def __init__(self, dut):
        self.dut = dut

    async def drive(self, test_data: fma_test_data):
        self.dut.a.value = test_data.a_logic
        self.dut.b.value = test_data.b_logic
        self.dut.c.value = test_data.c_logic
        self.dut.mode.value = test_data.mode_logic
        self.dut.round_mode.value = 0
        self.dut.valid_in.value = 1
        await RisingEdge(self.dut.clk)
        while self.dut.ready_in.value != 1:
            await RisingEdge(self.dut.clk)
        self.dut.valid_in.value = 0

    async def drive_from_json(self, json_file):
        with open(json_file, 'r') as f:
            data_list = json.load(f)
        for data_dict in data_list:
            test_data = fma_test_data()
            test_data.mode = fma_test_mode(data_dict['mode'])
            test_data.a_logic = LogicArray(data_dict['a_logic'], Range(31, 'downto', 0))
            test_data.b_logic = LogicArray(data_dict['b_logic'], Range(31, 'downto', 0))
            test_data.c_logic = LogicArray(data_dict['c_logic'], Range(31, 'downto', 0))
            test_data.mode_logic = LogicArray(data_dict['mode'], Range(3, 'downto', 0))
            await self.drive(test_data)

class Monitor:
    def __init__(self, dut):
        self.dut = dut

    async def collect(self):
        while self.dut.valid_out.value != 1:
            await RisingEdge(self.dut.clk)
        return LogicArray(self.dut.result.value)

class Scoreboard:
    def __init__(self):
        self.max_ulp = 0
        self.total_ulp = 0
        self.count = 0
        self.errors = []

    def check(self, test_data: fma_test_data):
        test_data.cal_ulp_error()
        for ulp in test_data.ulp_error:
            self.max_ulp = max(self.max_ulp, ulp)
            self.total_ulp += ulp
            self.count += 1
            if ulp > 1:
                self.errors.append(test_data)

    def report(self):
        avg_ulp = self.total_ulp / self.count if self.count > 0 else 0
        return f"Max ULP: {self.max_ulp}, Avg ULP: {avg_ulp:.2f}, Errors: {len(self.errors)}"

    def save_errors(self, filename):
        with open(filename, 'w') as f:
            json.dump([self._to_dict(e) for e in self.errors], f, indent=2)

    def _to_dict(self, test_data):
        return {
            'mode': test_data.mode.value,
            'a': [float(x) if hasattr(x, '__float__') else int(x) for x in test_data.a],
            'b': [float(x) if hasattr(x, '__float__') else int(x) for x in test_data.b],
            'c': [float(x) if hasattr(x, '__float__') else int(x) for x in test_data.c],
            'a_logic': test_data.a_logic.to_unsigned(),
            'b_logic': test_data.b_logic.to_unsigned(),
            'c_logic': test_data.c_logic.to_unsigned(),
            'result_dut': [float(x) if hasattr(x, '__float__') else int(x) for x in test_data.result_dut],
            'result_true': [float(x) if hasattr(x, '__float__') else int(x) for x in test_data.result_true],
            'result_dut_logic': test_data.result_dut_logic.to_unsigned(),
            'result_true_logic': test_data.result_true_logic.to_unsigned(),
            'ulp_error': test_data.ulp_error
        }

def save_test_data(test_data_list, filename):
    with open(filename, 'w') as f:
        data = []
        for td in test_data_list:
            data.append({
                'mode': td.mode.value,
                'a': [float(x) if hasattr(x, '__float__') else int(x) for x in td.a],
                'b': [float(x) if hasattr(x, '__float__') else int(x) for x in td.b],
                'c': [float(x) if hasattr(x, '__float__') else int(x) for x in td.c],
                'a_logic': td.a_logic.to_unsigned(),
                'b_logic': td.b_logic.to_unsigned(),
                'c_logic': td.c_logic.to_unsigned(),
                'result_dut': [float(x) if hasattr(x, '__float__') else int(x) for x in td.result_dut] if td.result_dut else [],
                'result_true': [float(x) if hasattr(x, '__float__') else int(x) for x in td.result_true] if td.result_true else [],
                'result_dut_logic': td.result_dut_logic.to_unsigned() if td.result_dut_logic else 0,
                'result_true_logic': td.result_true_logic.to_unsigned() if td.result_true_logic else 0,
                'ulp_error': td.ulp_error if td.ulp_error else []
            })
        json.dump(data, f, indent=2)

@cocotb.test()
async def test_fma_random(dut):
    clock = Clock(dut.clk, 10, unit="ns")
    cocotb.start_soon(clock.start())

    dut.rst_n.value = 0
    dut.ready_out.value = 1
    await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)

    driver = Driver(dut)
    monitor = Monitor(dut)
    scoreboard = Scoreboard()

    test_data_list = []
    modes = [fma_test_mode.standard_bf16,
             fma_test_mode.standard_fp16,
             fma_test_mode.mixed_int8_int32,
             fma_test_mode.mixed_int4_int32,
             fma_test_mode.mixed_fp16_fp32, 
             fma_test_mode.mixed_bf16_fp32]

    for mode in modes:
        for _ in range(10000):
            td = fma_test_data()
            td.gen_random_fma_test_data(mode)
            # cocotb.log.info(f"td is {td}")
            await driver.drive(td)
            td.result_dut_logic = await monitor.collect()
            td.parse_result(mode)
            # import pdb; pdb.set_trace()
            td.cal_reference_result(mode)
            scoreboard.check(td)
            test_data_list.append(td)

    save_test_data(test_data_list, 'test_data.json')
    scoreboard.save_errors('test_errors.json')
    dut._log.info(scoreboard.report())

