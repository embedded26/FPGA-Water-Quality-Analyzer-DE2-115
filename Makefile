# Simulation, lint and synthesis check. Needs Icarus Verilog, Verilator and Yosys.
RTL     := $(sort $(wildcard rtl/*.v))
MODELS  := $(sort $(wildcard sim/models/*.v))
TESTS   := $(patsubst sim/tb_%.v,%,$(sort $(wildcard sim/tb_*.v)))
BUILD   := build

.PHONY: all test lint synth test-gates test-timing clean $(TESTS)
all: lint test synth test-gates test-timing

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

# Yosys maps the design to Cyclone IV E cells. This finds code that cannot be
# built, but it does not place, route or check timing. Use Quartus for that.
synth:
	@mkdir -p $(BUILD)
	yosys -q -l $(BUILD)/synth.log -p "read_verilog $(RTL); \
		synth_intel -family cycloneive -top de2_115_top; \
		select -assert-none t:\$$dlatch* t:\$$_DLATCH*; check -assert; tee -o $(BUILD)/cells.txt stat"
	@sed -n '/design hierarchy/,$$p' $(BUILD)/cells.txt

VERILATE := verilator --binary --timing -j 0 -Wno-lint -Wno-style -Isim

# The top-level testbench again, on the netlist of Cyclone IV E cells instead of
# the source. Finds differences between simulation and synthesis. The waived
# warning is about speed: carry chains look like loops to Verilator.
$(BUILD)/netlist.v: $(RTL) sim/cells/tristate_map.v
	@mkdir -p $(BUILD)
	yosys -q -p "read_verilog $(RTL); \
		chparam -set CLK_HZ 10000000 -set SAMPLE_HZ 20000 -set LOG2_AVG 3 -set T_CONV_US 1000 \
			-set T_PAUSE_US 200 -set T_POWER_US 16000 de2_115_top; \
		synth_intel -family cycloneive -top de2_115_top; \
		techmap -map sim/cells/tristate_map.v; write_verilog -noattr $@"

test-gates: $(BUILD)/netlist.v
	$(VERILATE) -Wno-UNOPTFLAT -DGATE_LEVEL --top-module tb_de2_115_top -Mdir $(BUILD)/gates sim/tb_de2_115_top.v \
		$(MODELS) sim/cells/cycloneive_cells.v $< > $(BUILD)/gates.log || { cat $(BUILD)/gates.log; exit 1; }
	$(BUILD)/gates/Vtb_de2_115_top

# The configuration for the board, without shortened waits. About 40 seconds.
test-timing:
	@mkdir -p $(BUILD)
	$(VERILATE) -CFLAGS -O2 --top-module board_timing -Mdir $(BUILD)/timing sim/board_timing.v \
		$(MODELS) $(RTL) > $(BUILD)/timing.log || { cat $(BUILD)/timing.log; exit 1; }
	$(BUILD)/timing/Vboard_timing

clean:
	rm -rf $(BUILD)
