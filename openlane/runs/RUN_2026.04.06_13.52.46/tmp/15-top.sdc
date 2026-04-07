###############################################################################
# Created by write_sdc
# Mon Apr  6 13:57:37 2026
###############################################################################
current_design top
###############################################################################
# Timing Constraints
###############################################################################
create_clock -name clk -period 20.0000 [get_ports {clk}]
set_clock_transition 0.1500 [get_clocks {clk}]
set_clock_uncertainty 0.2500 clk
set_propagated_clock [get_clocks {clk}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {afe_miso}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_done}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_error}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[0]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[1]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[2]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[3]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[4]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[5]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[6]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_data[7]}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_rx_valid}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {resetn}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {se_scl_i}]
set_input_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {se_sda_i}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {afe_cs_n}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {afe_mosi}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {afe_sclk}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[0]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[1]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[2]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[3]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[4]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[5]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[6]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_data[7]}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_req}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {nfc_tx_valid}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {se_scl_o}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {se_scl_oe}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {se_sda_o}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {se_sda_oe}]
set_output_delay 4.0000 -clock [get_clocks {clk}] -add_delay [get_ports {trap}]
###############################################################################
# Environment
###############################################################################
set_load -pin_load 0.0334 [get_ports {afe_cs_n}]
set_load -pin_load 0.0334 [get_ports {afe_mosi}]
set_load -pin_load 0.0334 [get_ports {afe_sclk}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_req}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_valid}]
set_load -pin_load 0.0334 [get_ports {se_scl_o}]
set_load -pin_load 0.0334 [get_ports {se_scl_oe}]
set_load -pin_load 0.0334 [get_ports {se_sda_o}]
set_load -pin_load 0.0334 [get_ports {se_sda_oe}]
set_load -pin_load 0.0334 [get_ports {trap}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[7]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[6]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[5]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[4]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[3]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[2]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[1]}]
set_load -pin_load 0.0334 [get_ports {nfc_tx_data[0]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {afe_miso}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {clk}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_done}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_error}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_valid}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {resetn}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {se_scl_i}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {se_sda_i}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[7]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[6]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[5]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[4]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[3]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[2]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[1]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {nfc_rx_data[0]}]
set_timing_derate -early 0.9500
set_timing_derate -late 1.0500
###############################################################################
# Design Rules
###############################################################################
set_max_transition 0.7500 [current_design]
set_max_fanout 10.0000 [current_design]
