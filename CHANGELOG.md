# Changelog

## Unreleased

### Added
- The complete Verilog design for the DE2-115: sensor interfaces, averaging, calibration, limits,
  LCD and seven-segment output.
- A self-checking testbench for every module and one for the whole design.
- A simulation of the synthesised Cyclone IV netlist, and one with the real 50 MHz timing.
- Quartus project with pins and clock constraint.
- Automatic checks on every pull request: lint, simulation, synthesis with Yosys
  and simulation of the result.

### Fixed
- When a sensor came back in unsafe water, the status was SAFE until its next reading.

### Known limits
- Not compiled with Quartus yet, so there is no timing report.
- Not run on a board or with real sensors yet.
