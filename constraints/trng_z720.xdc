# Zynq Z7-20 (XC7Z020-CLG484) constraints for TRNG
# PL clock sourced from PS FCLK_CLK0

# Primary clock — 100 MHz from PS (set in Vivado block design)
# create_clock handled by the PS7 IP; no XDC create_clock needed here.

# ADC0804 interface — IO Bank 34 (3.3V LVCMOS)
set_property PACKAGE_PIN  M19 [get_ports adc_cs_n]
set_property PACKAGE_PIN  M20 [get_ports adc_rd_n]
set_property PACKAGE_PIN  L19 [get_ports adc_wr_n]
set_property PACKAGE_PIN  L20 [get_ports adc_intr_n]
set_property PACKAGE_PIN  K19 [get_ports {adc_data[0]}]
set_property PACKAGE_PIN  K20 [get_ports {adc_data[1]}]
set_property PACKAGE_PIN  J19 [get_ports {adc_data[2]}]
set_property PACKAGE_PIN  J20 [get_ports {adc_data[3]}]
set_property PACKAGE_PIN  H19 [get_ports {adc_data[4]}]
set_property PACKAGE_PIN  H20 [get_ports {adc_data[5]}]
set_property PACKAGE_PIN  G19 [get_ports {adc_data[6]}]
set_property PACKAGE_PIN  G20 [get_ports {adc_data[7]}]

set_property IOSTANDARD LVCMOS33 [get_ports {adc_*}]

# Analog liveness comparator outputs (Bank 34)
set_property PACKAGE_PIN  F19 [get_ports chua_active]
set_property PACKAGE_PIN  F20 [get_ports zener_active]
set_property PACKAGE_PIN  E19 [get_ports rf_active]
set_property IOSTANDARD LVCMOS33 [get_ports {chua_active zener_active rf_active}]

# UART TX — routed to USB-UART bridge on EDGE board
set_property PACKAGE_PIN  B19 [get_ports uart_tx]
set_property IOSTANDARD LVCMOS33 [get_ports uart_tx]

# LEDs (Bank 35, 1.8V on EDGE board)
set_property PACKAGE_PIN  W14 [get_ports {led[0]}]
set_property PACKAGE_PIN  Y14 [get_ports {led[1]}]
set_property PACKAGE_PIN  T11 [get_ports {led[2]}]
set_property PACKAGE_PIN  T10 [get_ports {led[3]}]
set_property IOSTANDARD LVCMOS18 [get_ports {led[*]}]

# ADC data lines — false path (async latch, CDC handled in RTL)
set_false_path -from [get_ports {adc_data[*]}]
set_false_path -from [get_ports adc_intr_n]

# Liveness inputs — slow-changing analog comparator outputs
set_false_path -from [get_ports {chua_active zener_active rf_active}]

# Output timing — UART and LEDs are not timing-critical
set_false_path -to [get_ports uart_tx]
set_false_path -to [get_ports {led[*]}]
