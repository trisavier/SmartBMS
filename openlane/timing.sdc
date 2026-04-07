create_clock -name clk -period 20.0 [get_ports clk]

set_input_delay  2.0 -clock clk [all_inputs]
set_output_delay 2.0 -clock clk [all_outputs]

# Remove delays for clk/rst
set_input_delay 0 -clock clk [get_ports clk]
set_input_delay 0 -clock clk [get_ports resetn]

# Reset is asynchronous — exclude from timing analysis
set_false_path -from [get_ports resetn]
