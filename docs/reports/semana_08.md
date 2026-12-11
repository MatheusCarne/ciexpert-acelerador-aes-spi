# Relatório Técnico — Semana 8: Síntese Lógica Inicial (`w08-synthesis-baseline-v1.0`)

**Projeto:** MiniSoC — Acelerador AES-128 + Interface SPI + Memória Compartilhada (`ciexpert-acelerador-aes-spi`)  
**Etapa:** Semana 8 — Síntese Lógica Inicial (`Baseline`)  
**Servidor / Ambiente:** `srv-microeletronica3` | Synopsys Design Compiler (`dc_shell`) `X-2025.06-SP2`  
**Biblioteca / PDK:** SAED32 RVT (`saed32rvt_tt1p05v25c.db`, canto típico `tt`, `1.05 V`, `25 °C`)  
**Base RTL:** v1.0 (pós-validação CDC e simulação da Semana 7)  

## 1. Visão Geral e Evolução em Relação às Semanas Anteriores

Na **Semana 7**, o foco esteve na integração RTL (v1.0), na análise de *Clock Domain Crossing* (CDC) entre os domínios de clock (`clk`, `sys_clk`, `spi_sclk`, `mem_clk`) e na validação funcional via simulação. A partir dessa base RTL validada, a **Semana 8** marca a transição da verificação funcional/CDC para a **implementação física inicial (síntese lógica no Design Compiler)** utilizando a biblioteca de células padrão SAED32 RVT (`saed32rvt_tt1p05v25c.db`).

### Comparativo: Semanas Anteriores vs. Semana 8

| Dimensão | Semanas Anteriores (até Semana 7) | Semana 8 — Síntese Lógica Inicial (`w08-synthesis-baseline-v1.0`) |
| :--- | :--- | :--- |
| **Foco principal** | Integração RTL v1.0, sincronização CDC, simulação comportamental | Restrições de *timing* (`SDC`), elaboração e mapeamento lógico em células SAED32 RVT |
| **Ambiente de execução** | Simulação RTL / análise CDC | Síntese no `dc_shell` (`X-2025.06-SP2`) em `srv-microeletronica3` com `saed32rvt_tt1p05v25c.db` |
| **Tratamento de PLL e Memória** | Modelos comportamentais (`minisoc_pll_mock.sv` e `minisoc_memory.sv` de `1024 x 32`) | Avaliados com síntese direta (1ª rodada) e isolados via *stubs* de caixa-preta (`syn/bb_stubs.sv` + `set_black_box` / `set_dont_touch` na 2ª rodada) |
| **Estilo de codificação RTL** | Foco em comportamento/simulação | Ajustes de síntese: eliminação de atribuição mista (`VER-134`) em `rtl/minisoc_top/minisoc_top.sv` e diagnóstico de `ELAB-305` em `minisoc_pll_mock.sv` |
| **Artefatos produzidos** | RTL v1.0, testbenches/relatórios de simulação e CDC | `syn/minisoc_top.sdc`, `syn/run_dc.tcl`, `syn/bb_stubs.sv`, netlists `*_synth.v`, SDCs mapeados e relatórios `qor`, `area`, `timing`, `power` e `check_design` |


## 2. Restrições de Timing (`syn/minisoc_top.sdc`) e Domínios de Clock

As restrições de *timing* da Semana 8 foram escritas em `syn/minisoc_top.sdc` para representar os quatro domínios de clock do sistema e os grupos assíncronos alinhados à análise de CDC da Semana 7:

* **`clk` (clock primário de referência):** período de `0.50 ns` (`2.0 GHz`).
* **`sys_clk` (clock gerado pelo PLL):** criado via `create_generated_clock` a partir de `clk` com divisão por 4 (`-divide_by 4`), resultando em período efetivo de `2.00 ns` (`500.0 MHz`) ancorado no pino de saída do PLL (`u_pll_mock/clkout`).
* **`spi_sclk` (clock da interface SPI):** período de `40.00 ns` (`25.0 MHz`), com `set_input_delay` (`4.00 ns`) em `spi_cs_n` e `spi_mosi`, e `set_output_delay` (`4.00 ns`) em `spi_miso`.
* **`mem_clk` (clock da interface de memória):** período de `5.00 ns` (`200.0 MHz`), com `set_input_delay` (`1.00 ns`) em `mem_i_data[*]`, `mem_i_wr_en` e `mem_i_addr[*]`, e `set_output_delay` (`1.00 ns`) em `mem_o_data[*]`.
* **Grupos assíncronos e reset:** `set_clock_groups -asynchronous` separando `{clk sys_clk}`, `{spi_sclk}` e `{mem_clk}`, além de `set_false_path -from [get_ports rst_n]`.


## 3. Alterações no RTL e Estratégia de Síntese (`syn/run_dc.tcl` e `syn/bb_stubs.sv`)

Durante a preparação e execução da síntese no Design Compiler, foram aplicadas e documentadas as seguintes alterações e decisões:

1. **Correção de atribuição mista (`VER-134`) em `rtl/minisoc_top/minisoc_top.sv`:** No bloco sequencial iniciado por volta da linha 419 (com reset assíncrono em `<=`), `raw_block_q` e `core_in_q` recebiam atribuições bloqueantes (`=`) em ramificações do `case` (`MODE_ECB`, `MODE_CBC`, `MODE_CTR`, `default`). As atribuições foram padronizadas para não bloqueantes (`<=`), eliminando o `VER-134` na compilação PRESTO HDLC.
2. **Diagnóstico de construção não sintetizável em `rtl/minisoc_pll/minisoc_pll_mock.sv` (`ELAB-305`):** Na linha 54 (`default: divided_clk <= clkin;`), o sinal de clock `clkin` é usado como dado atribuído a um registrador, o que provoca `Error: ./rtl/minisoc_pll/minisoc_pll_mock.sv:54: Clock clkin used as data. (ELAB-305)` durante a elaboração.
3. **Duas rodadas de síntese para comparação (Baseline com Memória em FFs vs. Baseline com Caixas-Pretas `_bb`):**
   * **Rodada 1 (`syn/run_dc.tcl` inicial):** Tentou elaborar todos os `.sv` diretamente, marcando `minisoc_pll_mock` e `minisoc_memory` com `set_dont_touch`. Como `minisoc_pll_mock` falhou na elaboração (`ELAB-305` / `LINK-5`) e `minisoc_memory` (`logic [31:0] mem [0:1023]`) foi mapeada em flip-flops pelo DC, o projeto teve `32.800` registradores na memória e rede `active_mem_clk` com `32.800` cargas.
   * **Rodada 2 (`syn/bb_stubs.sv` + `syn/run_dc.tcl` atualizado):** Para preservar os arquivos originais em `rtl/` intactos e evitar `ELAB-305` e a expansão de `32.768` bits de memória em flip-flops, foram criados *stubs* de interface em `syn/bb_stubs.sv` e aplicados `set_black_box true` e `set_dont_touch` em `minisoc_pll_mock` e `minisoc_memory`.


## 4. Resultados Comparativos: Rodada 1 (`*_w08.rpt`) vs. Rodada 2 (`*_w08_bb.rpt`)

| Métrica | Rodada 1 (`*_w08.rpt` — Memória em FFs) | Rodada 2 (`*_w08_bb.rpt` — Stubs Black-Box) | Variação / Interpretação |
| :--- | :--- | :--- | :--- |
| **Tempo de compilação (`compile_ultra`)** | `1396.62 s` (~`23.3 min`) | `483.46 s` (~`8.1 min`) | Redução de `~65.4%` no tempo de síntese |
| **Células folha (`Leaf Cell Count`)** | `158,571` | `46,959` | Redução de `~70.4%` (`-111,612` células) |
| **Células combinacionais** | `124,078` | `45,266` | Redução de `~63.5%` |
| **Células sequenciais** | `34,493` | `1,693` | Queda de `~95.1%` ao remover os ~`32,800` FFs da memória |
| **Área combinacional** | `325,026.04` | `108,224.17` | Redução de `~66.7%` |
| **Área não combinacional** | `229,010.94` | `12,265.50` | Redução de `~94.6%` |
| **Área de interconexão (`Net Area`)** | `282,654.97` | `33,110.06` | Redução de `~88.3%` |
| **Área total (`Total area`)** | `836,691.95` | `153,599.73` | Redução de `~81.6%` (`~5.45x` menor) |
| **Potência dinâmica total** | `825.6690 mW` | `553.2853 mW` | Redução de `~33.0%` |
| **Potência de fuga (`Leakage`)** | `13.8280 mW` | `3.4392 mW` | Redução de `~75.1%` |
| **Potência total estimada** | `~839.49 mW` (`8.3949e+05 uW`) | `~556.72 mW` (`5.5672e+05 uW`) | Redução de `~33.7%` |
| **Violações DRC (`Max Trans` / `Max Cap`)** | `0` / `0` | `0` / `0` | Nenhuma violação elétrica em ambos os casos |
| **Timing `spi_sclk` (`25 MHz` / `40.00 ns`)** | WNS `+15.82 ns` (`0` violações) | WNS `+15.31 ns` (`0` violações) | **Atendido com folga** |
| **Timing `clk` (`2.0 GHz` / `0.50 ns`)** | WNS `-5.87 ns` (`511` caminhos) | WNS `-3.69 ns` (`545` caminhos) | Pior caminho caiu de `6.34 ns` para `4.17 ns` (11 níveis lógicos) |
| **Timing `sys_clk` (`500 MHz` / `2.00 ns`)** | WNS `-72.68 ns` (`33,889` caminhos) | WNS `-31.76 ns` (`1,139` caminhos) | Pior caminho caiu de `74.66 ns` para `33.74 ns` (155 níveis lógicos) |
| **Timing `mem_clk` (`200 MHz` / `5.00 ns`)** | WNS `-11.89 ns` (`32,800` caminhos) | Não reportado (memória em stub BB) | Pior caminho na Rodada 1: `15.86 ns` (17 níveis lógicos) |

## 5. Identificação de Caminhos Críticos, Gargalos e Latches

### Caminhos Críticos Observados
1. **Domínio `sys_clk` (`500 MHz` / `2.00 ns`):** Apresenta o pior *slack* negativo do projeto (`-31.76 ns` na Rodada 2, com `33.74 ns` de atraso e `155` níveis lógicos), refletindo a profundidade combinacional do *datapath* AES/controle mapeado sem *pipelining* extra em `500 MHz` na biblioteca SAED32 RVT.
2. **Domínio `clk` (`2.0 GHz` / `0.50 ns`):** Apresenta *slack* negativo (`-3.69 ns` na Rodada 2, com `4.17 ns` de atraso e `11` níveis lógicos entre `u_spi/reg_addr_o_reg[4]` e `u_spi/tx_latch_q_reg[16]`; na Rodada 1 chegou a `6.34 ns` para `iv_q_reg[0][25]`). Um período de `0.50 ns` (`2.0 GHz`) é bastante restritivo para lógica de decodificação e seleção de registradores largos sem *pipelining*.
3. **Domínio `mem_clk` (`200 MHz` / `5.00 ns`):** Na Rodada 1, o mapeamento da memória `1024 x 32` em flip-flops e multiplexadores largos produziu caminho crítico de `15.86 ns` (`17` níveis lógicos) e *slack* de `-11.89 ns`.

### Construções Ineficientes / Não Sintetizáveis e Verificação de Latches
* **Não sintetizável (`ELAB-305`):** `divided_clk <= clkin` no `default` do `case` em `rtl/minisoc_pll/minisoc_pll_mock.sv` (linha 54).
* **Ineficiente para síntese lógica sem macro SRAM:** Modelagem comportamental de array `1024 x 32` (`32,768` bits) em `rtl/minisoc_memory/minisoc_memory.sv`, que se não for substituída por macro/caixa-preta adequada gera dezenas de milhares de flip-flops, alta potência de rede de clock (`97.22%` na Rodada 1) e longos tempos de compilação.
* **Observação sobre *latches*:** O sinal `tx_latch_q_reg` no módulo SPI é um registrador flip-flop (`DFFARX1_RVT`), não um *latch* sensível a nível. Nos scripts, `all_registers -latches` gerou `CMD-010` (`unknown option '-latches'`) nos arquivos `latches_w08*.rpt` — ponto registrado para ajuste futuro do comando de relatório (usando `check_design` ou filtro de `is_latch`).


## 6. Registros de Logs e Evidências de Execução

### 6.1 Resumo de QoR — Rodada 1 (`syn/reports/qor_w08.rpt`)
```text
  Timing Path Group 'clk'
  Levels of Logic:               6.00 | Critical Path Slack:          -5.87
  Timing Path Group 'mem_clk'
  Levels of Logic:              17.00 | Critical Path Slack:         -11.89
  Timing Path Group 'spi_sclk'
  Levels of Logic:               1.00 | Critical Path Slack:          15.82
  Timing Path Group 'sys_clk'
  Levels of Logic:             154.00 | Critical Path Slack:         -72.68

  Leaf Cell Count:             158571
  Combinational Cell Count:    124078
  Sequential Cell Count:        34493
  Total area:                  836691.949705
  Nets With Violations:             0 | Max Trans Violations: 0 | Max Cap Violations: 0
  Design  WNS: 72.68  TNS: 597192.25  Number of Violating Paths: 34400
```

### 6.2 Resumo de QoR — Rodada 2 Black-Box (`syn/reports/qor_w08_bb.rpt`)
```text
  Timing Path Group 'clk'
  Levels of Logic:              11.00 | Critical Path Slack:          -3.69
  Timing Path Group 'spi_sclk'
  Levels of Logic:               1.00 | Critical Path Slack:          15.31
  Timing Path Group 'sys_clk'
  Levels of Logic:             155.00 | Critical Path Slack:         -31.76

  Leaf Cell Count:              46959
  Combinational Cell Count:     45266
  Sequential Cell Count:         1693
  Total area:                  153599.726409
  Nets With Violations:             0 | Max Trans Violations: 0 | Max Cap Violations: 0
  Design  WNS: 31.76  TNS: 17464.87  Number of Violating Paths: 1684
```

### 6.3 Resumo de Potência — Rodada 2 Black-Box (`syn/reports/power_w08_bb.rpt`)
```text
  Cell Internal Power  =   1.5802 mW    (0%)
  Net Switching Power  = 551.7051 mW  (100%)
                         ---------
  Total Dynamic Power    = 553.2853 mW  (100%)

  Cell Leakage Power     =   3.4392 mW
  Total                  5.5672e+05 uW
```

## 7. Plano de Correção e Próximos Passos

Em conformidade com o critério de aceite da Semana 8 (*síntese sem erros, sem latches não intencionais e com timing atendido nas frequências-alvo, ou com o plano de correção documentado*), ficam estabelecidas as seguintes ações:

1. **Integração de macro SRAM e modelo de PLL adequados:** Substituir os *stubs* temporários de caixa-preta (`syn/bb_stubs.sv`) pela macro/biblioteca de memória (`1024 x 32`) e modelo/macro de PLL apropriados para síntese e implementação física, além de corrigir/isolar a construção `divided_clk <= clkin` em `minisoc_pll_mock.sv`.
2. **Fechamento de *timing* em `sys_clk` e `clk`:** Avaliar com o instrutor as metas de frequência versus profundidade combinacional (`155` níveis em `sys_clk` e `11` níveis em `clk`), aplicando *pipelining* / estágios adicionais ou otimização de datapath e revisando restrições de borda (`input/output delay`, *false paths* e *multicycle paths* quando pertinentes).
3. **Refinamento do script de relatórios:** Substituir `all_registers -latches` por consulta válida de *latches* (`check_design` / filtro `is_latch`) para evitar `CMD-010` nos relatórios futuros.
