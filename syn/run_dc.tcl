# ==============================================================================
# syn/run_dc.tcl - Sintese logica inicial com PLL e memoria em black-box
# ==============================================================================

set PDK_DB_DIR "/home/anderson.soares/grupo_andersonsoares_vending/libs"
set search_path [list . ./rtl ./syn $PDK_DB_DIR $search_path]

set target_library [list saed32rvt_tt1p05v25c.db]
set link_library   [list "*" $target_library]

define_design_lib WORK -path ./syn/work

# Leitura da logica sintetizavel + stubs de caixa-preta (PLL e memoria)
analyze -format sverilog [list \
  syn/bb_stubs.sv \
  rtl/minisoc_spi/minisoc_spi.sv \
  rtl/minisoc_aes/minisoc_aes_sbox.sv \
  rtl/minisoc_aes/minisoc_aes_inv_sbox.sv \
  rtl/minisoc_aes/minisoc_aes_sub_bytes.sv \
  rtl/minisoc_aes/minisoc_aes_inv_sub_bytes.sv \
  rtl/minisoc_aes/minisoc_aes_shift_rows.sv \
  rtl/minisoc_aes/minisoc_aes_inv_shift_rows.sv \
  rtl/minisoc_aes/minisoc_aes_mix_columns.sv \
  rtl/minisoc_aes/minisoc_aes_inv_mix_columns.sv \
  rtl/minisoc_aes/minisoc_aes_add_round_key.sv \
  rtl/minisoc_aes/minisoc_aes_key_exp_round.sv \
  rtl/minisoc_aes/minisoc_aes_key_exp.sv \
  rtl/minisoc_aes/minisoc_aes_dp.sv \
  rtl/minisoc_aes/minisoc_aes_top.sv \
  rtl/minisoc_top/minisoc_top.sv \
]

elaborate minisoc_top
current_design minisoc_top
link

# Marca explicitamente minisoc_pll_mock e minisoc_memory como black-box e dont_touch
set_black_box true [get_designs minisoc_pll_mock]
set_black_box true [get_designs minisoc_memory]
set_dont_touch [get_designs minisoc_pll_mock]
set_dont_touch [get_designs minisoc_memory]

# Aplicacao das restricoes SDC
source ./syn/minisoc_top.sdc

# Verificacao de consistencia antes da sintese
check_design > ./syn/reports/check_design_bb.rpt

# Sintese logica inicial
compile_ultra

# Relatorios de baseline (com PLL e memoria em black-box)
report_area   -nosplit > ./syn/reports/area_w08_bb.rpt
report_timing -nosplit -max_paths 20 > ./syn/reports/timing_w08_bb.rpt
report_power  -nosplit > ./syn/reports/power_w08_bb.rpt
report_qor    > ./syn/reports/qor_w08_bb.rpt
all_registers -latches > ./syn/reports/latches_w08_bb.rpt

# Exportacao da netlist sintetizada e SDC de saida
write -format verilog -hierarchy -output ./syn/minisoc_top_w08_bb_synth.v
write_sdc ./syn/minisoc_top_w08_bb_mapped.sdc

exit
