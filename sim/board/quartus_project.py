#!/usr/bin/env python3
"""Reads the Quartus project, checks it, and prepares it for the open tools.

  quartus_project.py sources OUT          list of the design files, after checking the project settings
  quartus_project.py fpga NETLIST OUT     Verilog that connects the design to the nets of the board

The design is connected through the package pins: the project says which pin a port uses, and
de2_115_pins.csv, copied from the user manual of the board, says what is wired to that pin.
"""
import csv
import fnmatch
import json
import re
import shlex
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
QSF = ROOT / "quartus/water_quality.qsf"
PINS = Path(__file__).with_name("de2_115_pins.csv")

FAMILY, DEVICE, TOP = "Cyclone IV E", "EP4CE115F29C7", "de2_115_top"
OSCILLATOR_NS = 20.0                                     # the 50 MHz oscillator on the board
# Jumpers JP6 and JP7 set the voltage of their I/O banks. These are the positions the board ships with.
VOLTAGES = {"3.3V": "3.3-V LVTTL", "2.5V": "2.5 V", "JP6": "3.3-V LVTTL", "JP7": "2.5 V"}

# What each port has to reach, as in the tables of README.md. Ports that are not listed have the name
# that the manual uses.
WIRING = {
    "KEY0_N": "KEY[0]",
    "ADC_CS_N": "GPIO[0]", "ADC_SCLK": "GPIO[1]", "ADC_DIN": "GPIO[2]", "ADC_DOUT": "GPIO[3]", "OW_DQ": "GPIO[4]",
    "LEDG_SAFE": "LEDG[0]", "LEDR_UNSAFE": "LEDR[0]",
    "LEDR_ALARM[0]": "LEDR[1]", "LEDR_ALARM[1]": "LEDR[2]", "LEDR_ALARM[2]": "LEDR[3]",
    "LEDR_FAULT[0]": "LEDR[4]", "LEDR_FAULT[1]": "LEDR[5]", "LEDR_FAULT[2]": "LEDR[6]",
}

errors = []


def fail(message):
    errors.append(message)


def finish():
    for message in errors:
        print(f"ERROR: {message}", file=sys.stderr)
    sys.exit(1 if errors else 0)


def read_project():
    """Returns the global settings, the pins and the settings of single ports."""
    settings, pins, port_settings = {}, {}, {}
    for number, line in enumerate(QSF.read_text().splitlines(), 1):
        words = shlex.split(line, comments=True)
        if not words:
            continue
        where = f"{QSF.name}:{number}"
        if words[0] == "set_global_assignment" and len(words) == 4 and words[1] == "-name":
            settings.setdefault(words[2], []).append(words[3])
        elif words[0] == "set_location_assignment" and len(words) == 4 and words[2] == "-to":
            if words[3] in pins:
                fail(f"{where}: {words[3]} already has a pin")
            pins[words[3]] = words[1].removeprefix("PIN_")
        elif words[0] == "set_instance_assignment" and len(words) == 6 and words[4] == "-to":
            port_settings.setdefault(words[5], {})[words[2]] = words[3]
        else:
            fail(f"{where}: not understood: {line}")
    return settings, pins, port_settings


def read_constraints(settings):
    files = settings.get("SDC_FILE", [])
    if len(files) != 1 or not (QSF.parent / files[0]).is_file():
        fail(f"the project needs one existing SDC_FILE, it has {files}")
        return ""
    return re.sub(r"#.*", "", (QSF.parent / files[0]).read_text())


def clock_period(sdc):
    clocks = re.findall(r"create_clock\s+-name\s+\S+\s+-period\s+([\d.]+)\s+\[get_ports\s+(\S+)\]", sdc)
    if len(clocks) != 1 or clocks[0][1] != "CLOCK_50":
        fail(f"expected one clock, on CLOCK_50, found {clocks}")
        return OSCILLATOR_NS
    return float(clocks[0][0])


def sources(out):
    settings, _, _ = read_project()
    for name, wanted in (("FAMILY", FAMILY), ("DEVICE", DEVICE), ("TOP_LEVEL_ENTITY", TOP)):
        if settings.get(name) != [wanted]:
            fail(f"{name} is {settings.get(name)}, the board needs {wanted}")

    listed = [(QSF.parent / f).resolve() for f in settings.get("VERILOG_FILE", [])]
    present = set((ROOT / "rtl").glob("*.v"))
    if len(listed) != len(set(listed)):
        fail("a source file is listed twice")
    for path in sorted(set(listed) - present):
        fail(f"listed in the project but not in rtl/: {path.name}")
    for path in sorted(present - set(listed)):
        fail(f"in rtl/ but not in the project: {path.name}")

    period = clock_period(read_constraints(settings))
    if period != OSCILLATOR_NS:
        fail(f"the clock constraint is {period} ns, the oscillator on the board has {OSCILLATOR_NS} ns")
    if not errors:
        Path(out).write_text("".join(f"{path.relative_to(ROOT)}\n" for path in listed))
        print(f"Quartus project: {DEVICE}, {len(listed)} source files, clock {period:g} ns")


def fpga(netlist, out):
    settings, pins, port_settings = read_project()
    ports = json.loads(Path(netlist).read_text())["modules"][TOP]["ports"]
    with PINS.open(newline="") as file:
        board = {row["pin"]: row for row in csv.DictReader(file)}

    connections, used, pull_ups = [], {}, []
    for name, port in ports.items():
        width = len(port["bits"])
        nets = []
        for index in reversed(range(width)):
            bit = f"{name}[{index}]" if width > 1 else name
            pin = pins.pop(bit, None)
            if pin is None:
                fail(f"{bit} has no pin")                # Quartus would choose one, unconnected or worse
                continue
            if pin in used:
                fail(f"{bit} and {used[pin]} are both on pin {pin}")
            used[pin] = bit
            if pin not in board:
                fail(f"{bit}: nothing on the board is known to be on pin {pin}")
                continue
            signal = board[pin]["signal"]
            if signal != WIRING.get(bit, bit):
                fail(f"{bit} is on pin {pin}, which is {signal}, not {WIRING.get(bit, bit)}")
            wanted = VOLTAGES[board[pin]["voltage"]]
            standard = port_settings.get(bit, {}).get("IO_STANDARD")
            if standard != wanted:
                fail(f"{bit}: I/O standard {standard}, pin {pin} needs {wanted}")
            if port_settings.pop(bit, {}).get("WEAK_PULL_UP_RESISTOR") == "ON":
                pull_ups.append(signal)
            nets.append(signal)
        value = f"{{{', '.join(nets)}}}" if width > 1 else "".join(nets)
        connections.append(f"    .{name}({value})")
    for bit in sorted(set(pins) | set(port_settings)):
        fail(f"{bit} is in the project but is not a port of {TOP}")

    for pattern in " ".join(re.findall(r"get_ports\s+(\{[^}]*\}|[^\s\]]+)", read_constraints(settings))).split():
        pattern = pattern.strip("{}")
        if pattern and not fnmatch.filter(ports, pattern):
            fail(f"the timing constraints name {pattern}, which matches no port")

    if not errors:
        lines = [f"pullup ({net});" for net in pull_ups]
        lines.append(f"{TOP} fpga (\n" + ",\n".join(connections) + ");")
        text = re.sub(r"GPIO\[(\d+)\]", r"GPIO_\1", "\n".join(lines))              # as in sim/board_timing.v
        Path(out).write_text(text + "\n")
        print(f"Quartus project: {len(used)} pins and I/O standards match the board")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "sources":
        sources(sys.argv[2])
    elif len(sys.argv) == 4 and sys.argv[1] == "fpga":
        fpga(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
    finish()
