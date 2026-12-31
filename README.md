# FPGA Water Quality Analyzer (DE2-115)

[![CI](https://github.com/embedded26/FPGA-Water-Quality-Analyzer-DE2-115/actions/workflows/ci.yml/badge.svg)](https://github.com/embedded26/FPGA-Water-Quality-Analyzer-DE2-115/actions/workflows/ci.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/embedded26/FPGA-Water-Quality-Analyzer-DE2-115/badge)](https://scorecard.dev/viewer/?uri=github.com/embedded26/FPGA-Water-Quality-Analyzer-DE2-115)

Measures **pH, turbidity and temperature** in plain **Verilog** on the Terasic **DE2-115** board (Intel Cyclone IV E). There is no soft processor: sampling, filtering, calibration, limit checks and the displays all run in dedicated logic.

> [!NOTE]
> **Status: verified on a simulated DE2-115 with open tools, no Quartus needed.** One command configures a simulated board from the Quartus project and runs it with the real 50 MHz clock, the sensors and the display. It has never been built in Quartus or run on a real board, so there is no timing report for the chip and no measured accuracy.

```
pH sensor ────────┐                                                        ┌─▶ LCD 16x2
                  ├─▶ MCP3208 ─SPI─▶ average ─▶ calibration ─┐             ├─▶ 7-segment
Turbidity sensor ─┘    12-bit ADC     (256x)    (fixed point) ├─▶ limits ──┤
DS18B20 temperature ─1-Wire─▶ CRC check ─────────────────────┘             └─▶ status LEDs
```

What the simulated LCD shows:

```
pH  7.00   25.1C     pH  4.00   25.1C     pH  7.00   --.-C
NTU    7    SAFE     NTU    7  UNSAFE     NTU    7   FAULT
```

## Features

- **MCP3208 SPI master** at 1 MHz, two channels in turn, with 256-sample averaging
- **DS18B20 1-Wire master** with CRC, presence, short-circuit and power-dip checks
- **Fixed-point calibration** with a straight line for pH and a quadratic for turbidity, within 0.01 pH and 1 NTU of the floating-point formulas
- **Alarms with hysteresis**, so a reading near a limit does not flicker
- **Sensor faults never show as safe:** a broken wire, a missing sensor or a bad checksum gives FAULT, and so does a loose wire that is open for a single sample
- **HD44780 LCD driver** and eight seven-segment digits

## Run it without a board

On Ubuntu 24.04:

```sh
sudo apt-get install iverilog verilator yosys nextpnr-ice40 make python3
make -j2 board    # the simulated DE2-115 board, about four minutes
make -j4 all      # everything below
```

`make board` reads the Quartus project and checks every pin against the user manual of the board, and connects the design to the simulated board through those pins. The clock, the averaging and the waiting times are the real ones:

```
1400 ms  switched on
         LCD |pH  7.00   25.1C|  digits | 700   7|  LEDG0 1
             |NTU    7    SAFE|                     LEDR6-0 0000000
2600 ms  acid, pH 4
         LCD |pH  4.00   25.1C|  digits | 400   7|  LEDG0 0
             |NTU    7  UNSAFE|                     LEDR6-0 0000011
```

It then tries muddy water, unplugs the sensors, plugs them in again, loosens the ADC wire and presses reset. A second run starts the same board with the design as Cyclone IV E cells instead of source.

| Command | What it proves |
|---|---|
| `make test` | Each module on its own, see the table below |
| `make lint` | No warnings from Verilator |
| `make synth` | The files listed in the Quartus project fit together and become Cyclone IV E cells |
| `make test-gates` | Those cells behave like the source in nine situations, with shortened waits |
| `make board` | Chip, pins, I/O standards and clock of the Quartus project match the board, and the design works on it |
| `make test-project` | 17 faults put into the Quartus project are all found |
| `make timing` | Estimate: the longest path takes 18.5 ns of the 20 ns available |
| `make place-route` | On a different chip, a Lattice iCE40 HX8K, the placed and routed design reaches 76 MHz |

| Testbench | What it proves |
|---|---|
| `tb_adc_spi_ctrl` | All eight channels and 200 random values, with the clock and chip-select timing checked, and an unplugged ADC |
| `tb_avg_filter` | Averages match a reference, full scale does not wrap to zero, and one bad sample marks its average |
| `tb_scale_calib` | Every valid ADC code compared with both sensor formulas |
| `tb_temp_if` | Temperatures from the DS18B20 datasheet, plus bad CRC, missing sensor, shorted bus and recovery |
| `tb_quality_check` | Each limit, its hysteresis, and faults taking priority over alarms |
| `tb_bin2bcd` | All values from 0 to 9999 |
| `tb_de2_115_top` | The full design: nine situations, checked on the LCD, the digits and the LEDs |

The design takes about 3,000 logic cells and 770 registers, roughly 3% of the EP4CE115.

### What this does not prove

- **Timing on the EP4CE115.** No open tool can place and route this chip yet, so the 18.5 ns are an estimate. It uses wire and cell delays measured with Quartus on a smaller chip with the same logic cells in a slower speed grade, and a fixed allowance for each connection. [`estimate_timing.py`](sim/board/estimate_timing.py) lists them. The iCE40 result is real, but for another chip.
- **Anything electrical.** Pin voltages, bus noise and real sensors need the board.

## Build for a real board

Only this step needs Quartus Prime. The free Lite edition supports the chip.

1. Open `quartus/water_quality.qpf` in Quartus Prime. Device, pins, I/O standards and the 50 MHz clock constraint are already set.
2. Compile, and check that the timing report shows no violations.
3. Program the board. KEY0 is reset.

### Wiring

| Signal | DE2-115 GPIO header | Connect to |
|---|---|---|
| `ADC_CS_N` | GPIO[0] | MCP3208 CS |
| `ADC_SCLK` | GPIO[1] | MCP3208 CLK |
| `ADC_DIN` | GPIO[2] | MCP3208 DIN |
| `ADC_DOUT` | GPIO[3] | MCP3208 DOUT |
| `OW_DQ` | GPIO[4] | DS18B20 data, with 4.7 kΩ to 3.3 V |

> [!CAUTION]
> The FPGA pins are **3.3 V only**. Power the MCP3208 and the DS18B20 from 3.3 V. Each 5 V sensor output needs a 2:3 divider (10 kΩ and 20 kΩ) in front of the ADC, with 100 nF from the ADC input to ground.

pH is on ADC channel 0 and turbidity on channel 1.

### Displays

| Output | Shows |
|---|---|
| LCD | All three readings and the status |
| HEX7-HEX4 | pH times 100, because these digits have no decimal point |
| HEX3-HEX0 | Turbidity in NTU |
| LEDG0 / LEDR0 | Safe / unsafe |
| LEDR1-LEDR3 | Outside its limits: pH, turbidity, temperature |
| LEDR4-LEDR6 | Sensor fault: pH, turbidity, temperature |

## Limits and calibration

Default limits are pH 6.5 to 8.5, turbidity up to 50 NTU and 0 to 35 °C. They are parameters of `rtl/quality_check.v`.

The default calibration uses typical curves for low-cost sensors. **Calibrate with your own sensors** before trusting a reading: [docs/calibration.md](docs/calibration.md) shows how.

> [!WARNING]
> "SAFE" only means that three readings are inside their limits. It does not mean the water is safe to drink. One ADC step is about 4 NTU for this kind of turbidity sensor in clear water, so it cannot check drinking-water limits of a few NTU, and nothing here detects bacteria or chemicals.

## Repository structure

```
rtl/       Verilog source, top level in de2_115_top.v
sim/       testbenches, the simulated board, and models of the MCP3208, DS18B20, HD44780 and the Cyclone IV cells
quartus/   project, pin assignments and timing constraints
docs/      calibration guide
```

## What is left

- For a real board: compile in Quartus, check its timing report, then compare the readings with a reference meter
- Correct pH for temperature, which currently is only displayed

## Author

**Daksh Patel** · [LinkedIn](https://www.linkedin.com/in/daksh-patel-55b688180/)

Released under the [MIT License](LICENSE).
