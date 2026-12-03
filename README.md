# FPGA Water Quality Analyzer (DE2-115)

Real-time measurement of **pH, turbidity and temperature** implemented in **Verilog** on the Terasic **DE2-115** (Intel Cyclone IV E) board, with results shown on the board's displays.

## Overview

Sensor interfacing, conversion and threshold checks run in dedicated hardware rather than in software, giving deterministic, continuous measurement.

```
pH sensor ─────────┐
Turbidity sensor ──┼──▶ ADC interface ──▶ Scaling / calibration ──▶ Threshold logic ──▶ 7-segment + LCD + LEDs
Temperature sensor ┘        (SPI FSM)          (fixed-point)           (safe / unsafe)
```

## Design

| Block | Description |
|---|---|
| `adc_spi_ctrl` | FSM that reads the external ADC over SPI |
| `temp_if` | Temperature sensor interface |
| `scale_calib` | Fixed-point scaling of raw counts to engineering units |
| `quality_check` | Compares readings against limits and raises alerts |
| `display_ctrl` | Drives 7-segment displays, character LCD and status LEDs |
| `top` | Top level, clocking and reset |

## Tools

- Intel Quartus Prime (synthesis, place-and-route, timing analysis)
- ModelSim (RTL simulation and testbenches)
- DE2-115 board, external ADC and sensors

## Repository structure

```
├── rtl/           # Verilog source
├── sim/           # testbenches and simulation scripts
├── constraints/   # pin assignments and timing constraints (.qsf / .sdc)
├── quartus/       # Quartus project files
└── docs/          # block diagram and results
```

## Build and run

1. Open the project in `quartus/` with Quartus Prime.
2. Compile and check the timing report.
3. Program the DE2-115 over USB-Blaster.
4. Connect the sensors; readings appear on the displays and LEDs indicate the water status.

## Author

**Daksh Patel** · [LinkedIn](https://www.linkedin.com/in/daksh-patel-55b688180/)
