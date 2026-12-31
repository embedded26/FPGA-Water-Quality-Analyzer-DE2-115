# Changelog

## Unreleased

### Fixed
- A loose ADC wire could make unsafe water look safe. The wire reads as full scale while it is open, and the
  average hid that: with one sample in eight lost, water at pH 10 was shown as pH 7.92 and SAFE. Now every
  sample must be inside the range of the sensor and start with the null bit of the ADC. Otherwise the sensor
  has a fault until a complete average is good.

### Security
- The [OpenSSF Scorecard](https://scorecard.dev) rates the protection of this repository every week, and the README shows the result.
- Release files come with their signed build record. `gh attestation verify FILE --bundle FPGA-Water-Quality-Analyzer-DE2-115.intoto.jsonl --repo embedded26/FPGA-Water-Quality-Analyzer-DE2-115` checks a file without asking GitHub for the record.

## 3.0.0 - 2026-12-30

### Added
- The complete Verilog design for the DE2-115: sensor interfaces, averaging, calibration, limits,
  LCD and seven-segment output.
- A self-checking testbench for every module and one for the whole design.
- A simulation of the synthesised Cyclone IV netlist.
- A simulated DE2-115 board, `make board`. It takes the source files, pins and clock from the Quartus
  project and runs with the real 50 MHz clock and waiting times.
- Quartus project with pins and clock constraint, checked against the board on every change.
- A timing estimate for the Cyclone IV cells, and real place and route on a Lattice iCE40.
- Automatic checks on every pull request: lint, simulation, synthesis with Yosys
  and simulation of the result.
- A release workflow that builds and signs everything for a version and leaves a draft, which a person reads and publishes. It can be rehearsed.
- CodeQL and a check of new dependencies on every pull request.
- Issue forms, also for results on real hardware, and release notes in `docs/releases/`.

### Changed
- Synthesis uses the carry chains of the chip, as Quartus does.
- One more register in the LCD driver shortens the longest path from 20.3 to 18.5 ns (estimated).

### Fixed
- When a sensor came back in unsafe water, the status was SAFE until its next reading.

### Known limits
- Not compiled with Quartus, so there is no timing report for the chip.
- Not run on a board or with real sensors yet.
