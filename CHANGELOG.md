# Changelog

## Unreleased

### Added
- The complete Verilog design for the DE2-115: sensor interfaces, averaging, calibration, limits,
  LCD and seven-segment output.
- A self-checking testbench for every module and one for the whole design.
- Quartus project with pins and clock constraint.
- Automatic checks on every pull request: lint, simulation and synthesis with Yosys.

### Known limits
- Not compiled with Quartus yet, so there is no timing report.
- Not run on a board or with real sensors yet.
