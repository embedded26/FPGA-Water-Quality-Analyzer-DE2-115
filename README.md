# FPGA Water Quality Analyzer (DE2-115)

> [!IMPORTANT]
> **Status: design outline.** This repository contains only this README. No source code, simulation, Quartus project or test results are published here yet, so nothing below can be built or run from this repository. The text describes the intended design.

A design for measuring **pH, turbidity and temperature** in **Verilog** on the Terasic **DE2-115** (Intel Cyclone IV E) board, with results shown on the board's displays.

## Overview

Sensor interfacing, conversion and threshold checks are intended to run in dedicated hardware rather than in software, for deterministic, continuous measurement.

```
pH sensor ─────────┐
Turbidity sensor ──┼──▶ ADC interface ──▶ Scaling / calibration ──▶ Threshold logic ──▶ 7-segment + LCD + LEDs
Temperature sensor ┘        (SPI FSM)          (fixed-point)           (safe / unsafe)
```

## Planned design

| Block | Description |
|---|---|
| `adc_spi_ctrl` | FSM that reads the external ADC over SPI |
| `temp_if` | Temperature sensor interface |
| `scale_calib` | Fixed-point scaling of raw counts to engineering units |
| `quality_check` | Compares readings against limits and raises alerts |
| `display_ctrl` | Drives 7-segment displays, character LCD and status LEDs |
| `top` | Top level, clocking and reset |

## Planned tools

- Intel Quartus Prime (synthesis, place-and-route, timing analysis)
- ModelSim (RTL simulation and testbenches)
- DE2-115 board, external ADC and sensors

## Planned repository structure

None of these folders exist yet.

```
├── rtl/           # Verilog source
├── sim/           # testbenches and simulation scripts
├── constraints/   # pin assignments and timing constraints (.qsf / .sdc)
├── quartus/       # Quartus project files
└── docs/          # block diagram and results
```

## What is needed first

1. Verilog source for the blocks above.
2. A testbench for each block, with simulation results.
3. A Quartus project with pin assignments, timing constraints and a timing report.
4. Measurements on a DE2-115 board, with the sensors and calibration method stated.

Build instructions will be added with the source.

## Author

**Daksh Patel** · [LinkedIn](https://www.linkedin.com/in/daksh-patel-55b688180/)
