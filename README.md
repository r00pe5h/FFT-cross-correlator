# 256-Point FFT-Based Floating-Point Cross-Correlator on FPGA

A Verilog implementation of a 256-point cross-correlator that works in the frequency domain using single-precision (FP32) arithmetic, targeting the Xilinx Artix-7.

## Overview

Direct time-domain correlation needs on the order of N² operations. This design uses the correlation theorem to reduce that to order N log N:

```
x[n] ──► FFT ──► X[k] ──┐
                        ├──► conj(X[k]) · Y[k] ──► IFFT ──► r[n]
y[n] ──► FFT ──► Y[k] ──┘
```

The result is a **circular** cross-correlation. For linear correlation, zero-pad the inputs so that their combined length does not exceed 257 samples.

## Features

- 256-point transform with FP32 arithmetic
- Fully streaming architecture that issues one butterfly per clock cycle
- DIF forward FFT and DIT inverse FFT, so the bit-reversal permutations cancel and no explicit reordering stage is needed
- Floating-point operations built on the Xilinx Floating-Point Operator IP

## Target and Tools

| Item | Value |
|---|---|
| FPGA | Artix-7 `xc7a200tfbg484-1` |
| Target clock | 100 MHz |
| Synthesis and implementation | Vivado 2025.1 |
| Language | Verilog |

## Source Files

| File | Description |
|---|---|
| `fft_cross_correlator.v` | Top-level module and control |
| `cbutterfly.v` | Complex butterfly |
| `fp_cmul_ip.v` | Complex multiplier |
| `fp_mult_ip.v` | Wrapper for the floating-point multiplier IP |
| `twiddle_rom.v` | Twiddle factor ROM |
| `fp_math.vh` | Floating-point helper definitions |
| `fft_defs.vh` | Shared constants, including IP latencies |
| `gen_fp_ip.tcl` | Generates the Floating-Point Operator IP cores |

Constraints (XDC) and testbench files are also included.

## Getting Started

1. Clone the repository.
   ```bash
   git clone https://github.com/<your-username>/<repo-name>.git
   cd <repo-name>
   ```
2. Create a Vivado project for `xc7a200tfbg484-1` and add the Verilog sources, headers and XDC file.
3. Generate the IP cores from the Vivado Tcl console.
   ```tcl
   source gen_fp_ip.tcl
   ```
4. Add the testbench and run behavioral simulation.
5. Run synthesis and implementation, then check the timing report.

**Note:** the IP latencies configured in `gen_fp_ip.tcl` must match the constants in `fft_defs.vh`.

## Verification

The cross-correlator was tested with random input arrays, with a maximum observed error of about 0.03%.

## Author

**Roopesh**, Instrumentation and Control Engineering, NIT Tiruchirappalli
