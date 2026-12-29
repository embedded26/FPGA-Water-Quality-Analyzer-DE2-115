# FPGA Water Quality Analyzer (DE2-115)

[![CI](https://github.com/embedded26/FPGA-Water-Quality-Analyzer-DE2-115/actions/workflows/ci.yml/badge.svg)](https://github.com/embedded26/FPGA-Water-Quality-Analyzer-DE2-115/actions/workflows/ci.yml)

Measures **pH, turbidity and temperature** in plain **Verilog** on the Terasic **DE2-115** board (Intel Cyclone IV E). There is no soft processor: sampling, filtering, calibration, limit checks and the displays all run in dedicated logic.

> [!NOTE]
> **Status: verified in simulation, not yet run on a board.** Every module has a self-checking testbench, and the complete design is simulated at its board pins with models of the ADC, the temperature sensor and the LCD: as source, with the real 50 MHz timing, and as the netlist of Cyclone IV E cells after synthesis. It has not been compiled with Quartus or connected to real sensors, so there is no timing report and no measured accuracy yet.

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
- **Sensor faults never show as safe:** a broken wire, a missing sensor or a bad checksum gives FAULT
- **HD44780 LCD driver** and eight seven-segment digits

## Run the tests

On Ubuntu 24.04:

```sh
sudo apt-get install iverilog verilator yosys make
make -j4 test     # simulate every testbench, about 20 seconds
make lint         # Verilator
make synth        # Yosys, mapped to Cyclone IV E cells
make test-gates   # the complete design again, as that netlist
make test-timing  # 2.6 s with the values used on the board, about 40 seconds
```

| Testbench | What it proves |
|---|---|
| `tb_adc_spi_ctrl` | All eight channels and 200 random values, with the clock and chip-select timing checked |
| `tb_avg_filter` | Averages match a reference, and full scale does not wrap to zero |
| `tb_scale_calib` | Every valid ADC code compared with both sensor formulas |
| `tb_temp_if` | Temperatures from the DS18B20 datasheet, plus bad CRC, missing sensor, shorted bus and recovery |
| `tb_quality_check` | Each limit, its hysteresis, and faults taking priority over alarms |
| `tb_bin2bcd` | All values from 0 to 9999 |
| `tb_de2_115_top` | The full design: seven situations, checked on the LCD, the digits and the LEDs. `make test-gates` repeats them on the synthesised netlist |
| `board_timing` | The unshortened design for the board: 50 MHz, 256-sample averages, 750 ms temperature conversions |

Yosys reports about 2,400 logic cells and 750 registers, roughly 2% of the EP4CE115. Quartus will give somewhat different numbers.

The netlist simulation has no gate and wire delays. Whether the design reaches 50 MHz on the chip is only known after a Quartus compile, and pin voltages, bus noise and the real sensors need the board.

## Build for the board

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
sim/       testbenches, and models of the MCP3208, DS18B20, HD44780 and the Cyclone IV cells
quartus/   project, pin assignments and timing constraints
docs/      calibration guide
```

## What is left

- Compile in Quartus and publish the timing report
- Run on a DE2-115 with real sensors and compare with a reference meter
- Correct pH for temperature, which currently is only displayed

## Author

**Daksh Patel** · [LinkedIn](https://www.linkedin.com/in/daksh-patel-55b688180/)

Released under the [MIT License](LICENSE).
