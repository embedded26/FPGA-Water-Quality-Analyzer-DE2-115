#!/usr/bin/env python3
"""Puts one fault at a time into a copy of the Quartus project and expects quartus_project.py to find it.

  test_quartus_project.py NETLIST.json
"""
import contextlib
import io
import shutil
import sys
import tempfile
from pathlib import Path

import quartus_project as project

NETLIST = Path(sys.argv[1]).resolve()
ORIGINAL = project.QSF.parent

# What is wrong, file, text, replacement, and the message that must appear.
FAULTS = [
    ("other chip", "qsf", "EP4CE115F29C7\nset", "EP4CE115F23C7\nset", "DEVICE is"),
    ("other top level", "qsf", "ENTITY de2_115_top", "ENTITY top", "TOP_LEVEL_ENTITY is"),
    ("source file forgotten", "qsf", "set_global_assignment -name VERILOG_FILE ../rtl/seg7.v\n", "", "not in the project: seg7.v"),
    ("source file misspelt", "qsf", "rtl/seg7.v", "rtl/seg8.v", "not in rtl/: seg8.v"),
    ("no timing constraints", "qsf", "SDC_FILE de2_115.sdc", "SDC_FILE missing.sdc", "SDC_FILE"),
    ("wrong clock period", "sdc", "-period 20.000", "-period 40.000", "clock constraint is 40.0 ns"),
    ("clock constraint on another port", "sdc", "[get_ports CLOCK_50]", "[get_ports KEY0_N]", "expected one clock"),
    ("constraint for a port that is gone", "sdc", "HEX*", "SEG*", "SEG*, which matches no port"),
    ("pin forgotten", "qsf", "set_location_assignment PIN_Y17 -to ADC_DOUT\n", "", "ADC_DOUT has no pin"),
    ("pin used twice", "qsf", "PIN_AB21 -to ADC_DIN", "PIN_AC15 -to ADC_DIN", "both on pin AC15"),
    ("port with two pins", "qsf", "PIN_AB21 -to ADC_DIN", "PIN_AB21 -to ADC_CS_N", "already has a pin"),
    ("pin without anything on it", "qsf", "PIN_L4 -to LCD_EN", "PIN_A2 -to LCD_EN", "known to be on pin A2"),
    ("pin of the neighbouring segment", "qsf", "PIN_AB19 -to HEX4[0]", "PIN_AF18 -to HEX4[0]", "which is HEX5[5], not HEX4[0]"),
    ("LED of another alarm", "qsf", "PIN_F19 -to LEDR_ALARM[0]", "PIN_E19 -to LEDR_ALARM[0]", "which is LEDR[2], not LEDR[1]"),
    ("wrong voltage", "qsf", '"3.3-V LVTTL" -to OW_DQ', '"2.5 V" -to OW_DQ', "pin AC21 needs 3.3-V LVTTL"),
    ("pin for a port that is gone", "qsf", "-to LEDG_SAFE\n", "-to LEDG_OK\n", "LEDG_OK is in the project"),
    ("damaged line", "qsf", "set_location_assignment PIN_Y2 -to", "set_location_assignment PIN_Y2", "not understood"),
]


def run(folder):
    """Returns the messages for the project in this folder, and the generated Verilog."""
    project.ROOT = folder / "project"
    project.QSF = project.ROOT / "quartus/water_quality.qsf"
    project.errors.clear()
    out = folder / "out"
    fpga = ""
    with contextlib.redirect_stdout(io.StringIO()):
        project.sources(out)
        if not project.errors:
            project.fpga(NETLIST, out)
            fpga = out.read_text() if not project.errors else ""
    return list(project.errors), fpga


def main():
    failed = 0
    names = {"qsf": "water_quality.qsf", "sdc": "de2_115.sdc"}
    for what, kind, old, new, expected in [("unchanged project", "qsf", "", "", None), *FAULTS]:
        with tempfile.TemporaryDirectory() as folder:
            copy = Path(folder).resolve() / "project"
            shutil.copytree(ORIGINAL, copy / "quartus")
            shutil.copytree(ORIGINAL.parent / "rtl", copy / "rtl")
            path = copy / "quartus" / names[kind]
            text = path.read_text()
            if old not in text:
                sys.exit(f"ERROR: {what}: the project no longer contains {old!r}")
            path.write_text(text.replace(old, new) if old else text)
            messages, fpga = run(copy.parent)
        if expected is None:
            ok = not messages and ".LCD_RS(LCD_RS)" in fpga
        else:
            ok = any(expected in message for message in messages)
        print(f"{'ok  ' if ok else 'FAIL'}  {what}")
        if not ok:
            failed += 1
            print("      " + "\n      ".join(messages or ["no message"]))
    if failed:
        sys.exit(f"{failed} projects were not judged as expected")
    print(f"PASS: {len(FAULTS)} faults found in the Quartus project")


if __name__ == "__main__":
    main()
