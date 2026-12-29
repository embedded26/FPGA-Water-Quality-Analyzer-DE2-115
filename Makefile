# Simulation, lint and synthesis check. Needs Icarus Verilog, Verilator and Yosys.
RTL     := $(sort $(wildcard rtl/*.v))
MODELS  := $(sort $(wildcard sim/models/*.v))
TESTS   := $(patsubst sim/tb_%.v,%,$(sort $(wildcard sim/tb_*.v)))
BUILD   := build

.PHONY: all test lint synth clean $(TESTS)
all: lint test synth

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

clean:
	rm -rf $(BUILD)
