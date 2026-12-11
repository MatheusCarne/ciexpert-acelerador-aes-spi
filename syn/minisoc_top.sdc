# ==============================================================================
# syn/minisoc_top.sdc - Restricoes de timing baseline (Semana 8)
# ==============================================================================
current_design minisoc_top

# Clocks primarios
create_clock -name clk      -period 0.50  [get_ports clk]       ;# 2.0 GHz ref
create_clock -name spi_sclk -period 40.00 [get_ports spi_sclk]  ;# 25.0 MHz SPI
create_clock -name mem_clk  -period 5.00  [get_ports mem_clk]   ;# 200.0 MHz mem

# Clock gerado pelo PLL (2.0 GHz / 4 = 500.0 MHz / 2.00 ns)
create_generated_clock -name sys_clk \
  -source [get_ports clk] \
  -divide_by 4 \
  [get_pins u_pll_mock/clkout]

# Grupos de clocks assincronos (alinhados a analise CDC da Semana 7)
set_clock_groups -asynchronous \
  -group {clk sys_clk} \
  -group {spi_sclk} \
  -group {mem_clk}

# Reset e delays de entrada/saida
set_false_path -from [get_ports rst_n]

set_input_delay  -clock spi_sclk 4.00 [get_ports {spi_cs_n spi_mosi}]
set_output_delay -clock spi_sclk 4.00 [get_ports spi_miso]

set_input_delay  -clock mem_clk  1.00 [get_ports {mem_i_data[*] mem_i_wr_en mem_i_addr[*]}]
set_output_delay -clock mem_clk  1.00 [get_ports {mem_o_data[*]}]
