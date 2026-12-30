# Simulation, synthesis and timing with open tools. Needs Icarus Verilog, Verilator, Yosys and nextpnr.
RTL     := $(sort $(wildcard rtl/*.v))
MODELS  := $(sort $(wildcard sim/models/*.v))
TESTS   := $(patsubst sim/tb_%.v,%,$(sort $(wildcard sim/tb_*.v)))
BUILD   := build

.PHONY: all test lint synth board board-source board-netlist test-project test-gates timing place-route clean $(TESTS)
all: lint test synth timing place-route test-project test-gates board

test: $(TESTS)

$(TESTS): %: $(BUILD)/%.vvp
	vvp -N $<

$(BUILD)/%.vvp: sim/tb_%.v sim/check.vh $(MODELS) $(RTL)
	@mkdir -p $(BUILD)
	iverilog -g2012 -Wall -Wno-timescale -Isim -s tb_$* -o $@ $< $(MODELS) $(RTL)

# Waived: comparing counters with wider parameters, unused top bits, and the
# X_MIN = 0 comparison. Truncation warnings stay on.
lint:
	verilator --lint-only -Wall -Wno-WIDTHEXPAND -Wno-UNUSEDSIGNAL -Wno-UNSIGNED \
		--top-module de2_115_top $(RTL)

BOARD    := $(BUILD)/board
PROJECT  := python3 sim/board/quartus_project.py
SYNTH    := $(wildcard sim/cells/*)
VERILATE := verilator --binary --timing -j 0 -Wno-lint -Wno-style -Isim -I$(BOARD) -CFLAGS -O2

# The design for the board as Cyclone IV E cells, from the source files that the Quartus project lists.
$(BOARD)/netlist.json: $(RTL) $(SYNTH) $(wildcard quartus/*) sim/board/quartus_project.py
	@mkdir -p $(BOARD)
	$(PROJECT) sources $(BOARD)/sources.txt
	yosys -q -l $(BOARD)/synth.log -p "read_verilog $$(tr '\n' ' ' < $(BOARD)/sources.txt); script sim/cells/synth.ys; \
		tee -q -o $(BOARD)/cells.txt stat; write_verilog -noattr $(BOARD)/netlist.v; write_json $@"

synth: $(BOARD)/netlist.json
	@sed -n '/Number of cells/,$$p' $(BOARD)/cells.txt

# The simulated DE2-115 board. The FPGA is configured from the Quartus project and has the real clock
# and waiting times: once from source through every situation, once as Cyclone IV E cells at start-up.
board: board-source board-netlist

$(BOARD)/fpga.vh: $(BOARD)/netlist.json sim/board/de2_115_pins.csv
	$(PROJECT) fpga $< $@

board-source: $(BOARD)/fpga.vh
	$(VERILATE) --top-module board_timing -Mdir $(BOARD)/source sim/board_timing.v $(MODELS) \
		$$(cat $(BOARD)/sources.txt) > $(BOARD)/source.log || { cat $(BOARD)/source.log; exit 1; }
	$(BOARD)/source/Vboard_timing

# The waived warning is about speed: carry chains look like loops to Verilator.
board-netlist: $(BOARD)/fpga.vh
	$(VERILATE) -Wno-UNOPTFLAT -DNETLIST --flatten --top-module board_timing -Mdir $(BOARD)/cells sim/board_timing.v \
		$(MODELS) sim/cells/cycloneive_cells.v $(BOARD)/netlist.v > $(BOARD)/cells.log || { cat $(BOARD)/cells.log; exit 1; }
	$(BOARD)/cells/Vboard_timing

# Faults put into a copy of the Quartus project must be found.
test-project: $(BOARD)/netlist.json
	python3 sim/board/test_quartus_project.py $<

# Longest paths through the Cyclone IV E cells, with estimated delays. See the file for their source.
timing: $(BOARD)/netlist.json
	python3 sim/board/estimate_timing.py $<

# No open tool can place and route the EP4CE115. This does it for a different FPGA with the same kind
# of logic cell, a Lattice iCE40 HX8K, and fails if the design does not reach 50 MHz there.
place-route:
	@mkdir -p $(BUILD)/ice40
	yosys -q -p "read_verilog $(RTL); synth_ice40 -top de2_115_top -json $(BUILD)/ice40/netlist.json"
	nextpnr-ice40 --hx8k --package ct256 --freq 50 --seed 1 --pcf-allow-unconstrained --json $(BUILD)/ice40/netlist.json \
		--asc $(BUILD)/ice40/routed.asc > $(BUILD)/ice40/nextpnr.log 2>&1 || { tail -20 $(BUILD)/ice40/nextpnr.log; exit 1; }
	@grep 'Max frequency' $(BUILD)/ice40/nextpnr.log | tail -1

# The top-level testbench again, on cells instead of source and with shortened waits.
$(BUILD)/netlist.v: $(RTL) $(SYNTH)
	@mkdir -p $(BUILD)
	yosys -q -p "read_verilog $(RTL); \
		chparam -set CLK_HZ 10000000 -set SAMPLE_HZ 20000 -set LOG2_AVG 3 -set T_CONV_US 1000 \
			-set T_PAUSE_US 200 -set T_POWER_US 16000 de2_115_top; \
		script sim/cells/synth.ys; write_verilog -noattr $@"

test-gates: $(BUILD)/netlist.v
	$(VERILATE) -Wno-UNOPTFLAT -DGATE_LEVEL --top-module tb_de2_115_top -Mdir $(BUILD)/gates sim/tb_de2_115_top.v \
		$(MODELS) sim/cells/cycloneive_cells.v $< > $(BUILD)/gates.log || { cat $(BUILD)/gates.log; exit 1; }
	$(BUILD)/gates/Vtb_de2_115_top

clean:
	rm -rf $(BUILD)
