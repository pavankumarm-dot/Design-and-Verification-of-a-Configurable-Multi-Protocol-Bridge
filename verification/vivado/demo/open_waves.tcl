open_wave_database demo.wdb
if {[catch {add_wave /tb_bridge_integrated/clk /tb_bridge_integrated/rst_n /tb_bridge_integrated/cfg_addr /tb_bridge_integrated/cfg_we /tb_bridge_integrated/cfg_rdata /tb_bridge_integrated/busy /tb_bridge_integrated/uart_rxd /tb_bridge_integrated/uart_txd /tb_bridge_integrated/spi_m_sclk /tb_bridge_integrated/spi_m_cs_n /tb_bridge_integrated/mscl /tb_bridge_integrated/msda} reason]} {
    puts "Select demo signals in the Objects window. $reason"
}
