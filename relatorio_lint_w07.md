# Relatório de Lint — Semana 7 (RTL v1.0)

## Escopo Verificado
- `rtl/minisoc_pll/minisoc_pll_mock.sv`
- `rtl/minisoc_spi/minisoc_spi.sv`
- `rtl/minisoc_memory/minisoc_memory.sv`
- `rtl/minisoc_top/minisoc_top.sv`
- `rtl/minisoc_aes/*.sv`

## Resultado da Análise
- Compilação e elaboração no Synopsys VCS (`-sverilog -full64 -timescale=1ns/1ps +lint=all`) concluídas sem erros.
- Avisos `Lint-[UI]` (`rst_n` em `minisoc_memory.sv`) e `Lint-[NS]` (`default: ;` em `minisoc_top.sv`) tratados no RTL.
- Avisos `Lint-[NS]` remanescentes ocorrem apenas em delays (`#...`) e esperas de clock (`@(posedge ...)`) no testbench `tb/tb_semana07_e2e.sv`.
