# Block design: Zynq PS7 + AXI interconnect + AXI DMA + TRNG wrapper
# Sourced from create_project.tcl

create_bd_design "trng_system"

# Zynq PS7
set ps7 [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external "FIXED_IO, DDR" Master "Disable" Slave "Disable"} $ps7

# PS7 configuration: enable FCLK_CLK0 at 100 MHz, UART1, enable HP0 for DMA
set_property -dict {
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ  100
    CONFIG.PCW_UART1_PERIPHERAL_ENABLE   1
    CONFIG.PCW_USE_S_AXI_HP0             1
    CONFIG.PCW_USE_FABRIC_INTERRUPT       1
    CONFIG.PCW_IRQ_F2P_INTR               1
} $ps7

# AXI interconnect (1 master — PS M_AXI_GP0, 2 slaves — TRNG regs + DMA)
set ic [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_ic]
set_property CONFIG.NUM_SI 1 $ic
set_property CONFIG.NUM_MI 2 $ic

# AXI DMA (for bulk random data transfer to DDR)
set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma]
set_property -dict {
    CONFIG.c_include_sg          0
    CONFIG.c_sg_include_stscntrl_strm 0
    CONFIG.c_m_axi_mm2s_data_width 32
    CONFIG.c_m_axis_mm2s_tdata_width 32
} $dma

# TRNG RTL wrapper (black box — imported from RTL sources)
set trng [create_bd_cell -type module -reference trng_top trng_top_0]

# Clock connections
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins ps7/M_AXI_GP0_ACLK] \
    [get_bd_pins axi_ic/ACLK] \
    [get_bd_pins axi_ic/S00_ACLK] \
    [get_bd_pins axi_ic/M00_ACLK] \
    [get_bd_pins axi_ic/M01_ACLK] \
    [get_bd_pins trng_top_0/s_axi_aclk] \
    [get_bd_pins trng_top_0/m_axis_aclk] \
    [get_bd_pins trng_top_0/sys_clk] \
    [get_bd_pins axi_dma/s_axi_lite_aclk] \
    [get_bd_pins axi_dma/m_axi_s2mm_aclk]

# Reset
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_ps7
connect_bd_net [get_bd_pins ps7/FCLK_CLK0]       [get_bd_pins rst_ps7/slowest_sync_clk]
connect_bd_net [get_bd_pins ps7/FCLK_RESET0_N]   [get_bd_pins rst_ps7/ext_reset_in]
connect_bd_net [get_bd_pins rst_ps7/peripheral_aresetn] \
    [get_bd_pins trng_top_0/sys_rst_n] \
    [get_bd_pins trng_top_0/s_axi_aresetn] \
    [get_bd_pins trng_top_0/m_axis_aresetn] \
    [get_bd_pins axi_ic/ARESETN] \
    [get_bd_pins axi_ic/S00_ARESETN] \
    [get_bd_pins axi_ic/M00_ARESETN] \
    [get_bd_pins axi_ic/M01_ARESETN] \
    [get_bd_pins axi_dma/axi_resetn]

# AXI connections
connect_bd_intf_net [get_bd_intf_pins ps7/M_AXI_GP0]        [get_bd_intf_pins axi_ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_ic/M00_AXI]       [get_bd_intf_pins trng_top_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_ic/M01_AXI]       [get_bd_intf_pins axi_dma/S_AXI_LITE]

# AXI4-Stream: TRNG → DMA S2MM
connect_bd_intf_net [get_bd_intf_pins trng_top_0/M_AXIS]    [get_bd_intf_pins axi_dma/S_AXIS_S2MM]

# DMA → PS HP0 (write random data to DDR)
connect_bd_intf_net [get_bd_intf_pins axi_dma/M_AXI_S2MM]  [get_bd_intf_pins ps7/S_AXI_HP0]

# Address map
assign_bd_address [get_bd_addr_segs {trng_top_0/S_AXI/Reg}]
set_property offset 0x43C00000 [get_bd_addr_segs {ps7/Data/SEG_trng_top_0_Reg}]
set_property range  4K         [get_bd_addr_segs {ps7/Data/SEG_trng_top_0_Reg}]

assign_bd_address [get_bd_addr_segs {axi_dma/S_AXI_LITE/Reg}]
set_property offset 0x40400000 [get_bd_addr_segs {ps7/Data/SEG_axi_dma_Reg}]

# External ports for analog/ADC/UART signals
make_bd_pins_external [get_bd_pins trng_top_0/adc_cs_n]
make_bd_pins_external [get_bd_pins trng_top_0/adc_rd_n]
make_bd_pins_external [get_bd_pins trng_top_0/adc_wr_n]
make_bd_pins_external [get_bd_pins trng_top_0/adc_intr_n]
make_bd_pins_external [get_bd_pins trng_top_0/adc_data]
make_bd_pins_external [get_bd_pins trng_top_0/chua_active]
make_bd_pins_external [get_bd_pins trng_top_0/zener_active]
make_bd_pins_external [get_bd_pins trng_top_0/rf_active]
make_bd_pins_external [get_bd_pins trng_top_0/led]
make_bd_pins_external [get_bd_pins trng_top_0/uart_tx]

validate_bd_design
save_bd_design

puts "Block design created: trng_system"
