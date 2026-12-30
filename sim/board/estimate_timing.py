#!/usr/bin/env python3
"""Estimates the longest register-to-register paths of the netlist of Cyclone IV E cells.

  estimate_timing.py NETLIST.json

This is an estimate before placement, not a timing report: no open tool places and routes the
EP4CE115, so every connection between two cells is charged the same allowance. Fails if the longest
path does not fit into the clock period of the Quartus project.

Where the delays come from: the look-up table, register and wire delays were read from Quartus timing
reports of the Cyclone 10 LP 10CL016, speed grade 8, slow corner at 85 C, and published by the c10lp
project (github.com/kalj/c10lp, commit 6195d92, out/delays.json). The 90th percentile is used. That
chip has the logic cells of the Cyclone IV E family, and speed grade 8 is slower than the 7 of the
DE2-115. The reports have no carry chains: those delays are allowances. Signals with many loads and
cells that end up far apart take longer than the allowance.
"""
import json
import sys
from pathlib import Path

from quartus_project import TOP, clock_period, read_constraints, read_project

# Nanoseconds. A connection is one wire along a row, one along a column and the input of a logic block.
LUT = {"dataa": 0.481, "datab": 0.494, "datac": 0.327, "datad": 0.177}
LUT_OUTPUT = 0.029
CLOCK_TO_Q = 0.261 + 0.136
CONNECTION = 0.093 + 0.365 + 0.404 + 0.534
SETUP = {"d": 0.115, "ena": 0.795, "sclr": 0.795, "sload": 0.795, "asdata": 0.795}
INTO_CARRY, CARRY, CARRY_TO_SUM = 0.6, 0.1, 0.6          # allowances

OUTPUTS = {"combout", "cout", "q", "o"}


def main(path):
    module = json.loads(Path(path).read_text())["modules"][TOP]
    cells = module["cells"]
    unknown = {cell["type"] for cell in cells.values()} - {"dffeas", "cycloneive_lcell_comb", "cycloneive_io_obuf"}
    if unknown:
        sys.exit(f"ERROR: no delays for {sorted(unknown)}")
    drivers = {bit: (name, port) for name, cell in cells.items() for port, bits in cell["connections"].items()
               if port in OUTPUTS for bit in bits}
    names = {}
    for name, net in module["netnames"].items():
        for index, bit in enumerate(net["bits"]):
            if bit not in names or not net.get("hide_name"):
                names[bit] = f"{name}[{index}]" if len(net["bits"]) > 1 else name

    # Latest arrival at each net and the number of connections on the way there.
    arrival = {}

    def visit(bit):
        """Depth first, with its own stack because carry chains are long."""
        stack = [bit]
        while stack:
            bit = stack[-1]
            if bit in arrival:
                stack.pop()
                continue
            name, port = drivers.get(bit, (None, None))
            cell = cells.get(name)
            if cell is None or cell["type"] == "cycloneive_io_obuf":
                arrival[bit] = (0.0, 0)                  # a pin, outside the clocked paths
                stack.pop()
                continue
            if cell["type"] == "dffeas":
                arrival[bit] = (CLOCK_TO_Q, 0)
                stack.pop()
                continue
            uses_carry = cell["parameters"].get("sum_lutc_input") == "cin"
            sources = []
            for pin in ("dataa", "datab", "datac", "datad", "cin"):
                source = cell["connections"].get(pin, ["x"])[0]
                if isinstance(source, str):
                    continue                             # a constant
                if pin == "cin":
                    if port == "cout" or uses_carry:
                        sources.append((source, CARRY if port == "cout" else CARRY_TO_SUM, 0))
                elif port == "cout":
                    if pin in ("dataa", "datab"):
                        sources.append((source, CONNECTION + INTO_CARRY, 1))
                elif not (pin == "datac" and uses_carry):
                    sources.append((source, CONNECTION + LUT[pin] + LUT_OUTPUT, 1))
            missing = [source for source, _, _ in sources if source not in arrival]
            if missing:
                if len(stack) > 10 * len(cells):
                    sys.exit("ERROR: combinational loop")
                stack.extend(missing)
                continue
            arrival[bit] = max(((arrival[s][0] + delay, arrival[s][1] + hops) for s, delay, hops in sources),
                               default=(0.0, 0))
            stack.pop()
        return arrival[bit]

    paths = {}
    for cell in cells.values():
        if cell["type"] != "dffeas":
            continue
        register = names[cell["connections"]["q"][0]].split("[")[0]
        for pin, setup in SETUP.items():
            source = cell["connections"][pin][0]
            if not isinstance(source, str):
                delay, hops = visit(source)
                paths[register] = max(paths.get(register, (0, 0)), (delay + CONNECTION + setup, hops + 1))
    if len(paths) < 50:
        sys.exit(f"ERROR: only {len(paths)} registers found, the netlist was not understood")

    period = clock_period(read_constraints(read_project()[0]))
    print(f"Estimated longest paths, {period:g} ns allowed:")
    for register, (delay, hops) in sorted(paths.items(), key=lambda item: -item[1][0])[:5]:
        print(f"  {delay:5.1f} ns, {hops} connections, to {register}")
    longest = max(paths.values())[0]
    # What each connection may cost before some path no longer fits.
    limit = min(CONNECTION + (period - delay) / hops for delay, hops in paths.values())
    print(f"Each connection is charged {CONNECTION:.2f} ns. The design still fits at {limit:.2f} ns.")
    if longest > period:
        sys.exit("ERROR: the longest path does not fit into the clock period")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
