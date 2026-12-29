create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_clock_uncertainty

# The reset button and both sensor inputs pass through synchronisers.
set_false_path -from [get_ports {KEY0_N ADC_DOUT OW_DQ}]

# The displays, LEDs and sensor buses change thousands of clocks apart.
set_false_path -to [get_ports {ADC_* OW_DQ HEX* LCD_* LEDG_* LEDR_*}]
