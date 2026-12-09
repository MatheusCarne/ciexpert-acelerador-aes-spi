# Relatório de CDC — Semana 7 (RTL v1.0)

## Domínios de Clock
- `clk` (2 GHz always-on): banco de registradores e interface SPI.
- `spi_sclk` (até 25 MHz, Modo 0): deslocamento serial emoldurado por `spi_cs_n`.
- `sys_clk` (saída do `minisoc_pll_mock`): sequenciador de blocos (`minisoc_top`) e núcleo AES (`minisoc_aes_top`).
- `mem_clk` (até 200 MHz): acesso externo à memória compartilhada quando `MEM_SEL_AES == 0`.

## Cruzamentos Analisados
1. **`spi_sclk × clk`**: Captura serial sincronizada por `spi_cs_n` com transferência de comando/dado completo ao domínio `clk` e leitura em duas fases (`NOP`).
2. **`clk × sys_clk` (comando e status)**:
   - Comando `START`: sincronizado de `clk` para `sys_clk` via 2-FF (`start_sys_ff1`/`start_sys_ff2`) + detecção de borda (`start_sys_pulse`).
   - Status (`BUSY`, `DONE`, `ERROR`, `BLOCKS_DONE`): amostrados de `sys_clk` para `clk` via registradores de 2 estágios (`*_clk_ff1`/`*_clk_ff2`) sobre sinais estáveis durante/após a operação.
3. **`mem_clk × sys_clk` (troca de ownership da memória)**:
   - Memória `1024 × 32` single-port com posse mutuamente exclusiva controlada por `MEM_SEL_AES` (`0` = `mem_clk` externo; `1` = `sys_clk` do AES), comutada com o núcleo inativo.

## Conclusão
Nenhuma violação de CDC sem justificativa identificada para a baseline `rtl-v1.0`.
