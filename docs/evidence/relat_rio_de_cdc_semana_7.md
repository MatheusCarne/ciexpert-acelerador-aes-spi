# Relatório de CDC (*Clock Domain Crossing*) — Semana 7 (Baseline RTL v1.0)

* **Projeto:** Acelerador Criptográfico AES-128 via SPI (`ciexpert-acelerador-aes-spi`)
* **Especificação de Referência:** `DV_BlockGuide_MiniSoCAES_v1.0.0.pdf` (Seções 3, 4.2, 5, 7, 8 e 9)
* **Módulo Analisado:** `rtl/minisoc_top/minisoc_top.sv` e submódulos integrados
* **Baseline / Tags:** `rtl-v1.0` e `w07-top-integration-v1.0`

---

## 1. Visão Geral dos Domínios de Clock

O `minisoc_top` opera com quatro domínios de clock distintos, cada um com escopo funcional bem delimitado:

| Domínio de Clock | Frequência Nominal | Origem | Blocos / Lógica Alimentada |
| :--- | :--- | :--- | :--- |
| `clk` | $2\text{ GHz}$ (*always-on*) | Porta de topo `clk` | `minisoc_spi` (lado sistema), banco de registradores mapeados via SPI, `minisoc_pll_mock` e sincronizadores de status. |
| `spi_sclk` | Até $25\text{ MHz}$ (Modo 0) | Porta de topo `spi_sclk` | Registradores de deslocamento serial de recepção (`MOSI`) e transmissão (`MISO`) emoldurados por `spi_cs_n`. |
| `sys_clk` | $250\text{ MHz}$ (pós-divisor) | Saída `clkout` do `minisoc_pll_mock` | Sequenciador de blocos do `minisoc_top`, núcleo `minisoc_aes_top` e porta AES da `minisoc_memory` (quando `MEM_SEL_AES == 1`). |
| `mem_clk` | Até $200\text{ MHz}$ | Porta de topo `mem_clk` | Porta externa da `minisoc_memory` (quando `MEM_SEL_AES == 0`). |

---

## 2. Análise Detalhada dos Cruzamentos de Domínio

### 2.1. Cruzamento `spi_sclk × clk` (Interface SPI e Banco de Registradores)
* **Direção `spi_sclk` → `clk` (Escrita de Registradores e Comando de Leitura):**
  * Os 40 bits da transação SPI (`RW`, `ADDR[5:0]`, `RSV`, `DATA[31:0]`) são deslocados no domínio `spi_sclk` enquanto `spi_cs_n == 0`.
  * A transferência para o domínio `clk` ocorre apenas após a conclusão do quadro serial, com os barramentos `reg_addr_o` e `reg_wdata_o` estáveis durante a habilitação de escrita/leitura.
* **Direção `clk` → `spi_sclk` (Leitura de Registradores via `MISO`):**
  * O protocolo SPI do MiniSoC adota leitura em **duas fases** (Passo 2 e Passo 12 do modelo de programação): a primeira transação envia o endereço desejado e captura `reg_rdata_i` no domínio `clk` (`tx_latch_q`); a segunda transação (`NOP`, endereço `0x3F`) serializa o dado já estável em `spi_miso` no domínio `spi_sclk`.
* **Justificativa de Segurança:** O enquadramento por `spi_cs_n` e o protocolo de leitura em duas fases garantem tempo de *setup/hold* folgado entre o barramento lento (`spi_sclk` $\le 25\text{ MHz}$) e o domínio rápido (`clk` $= 2\text{ GHz}$), sem amostragem de barramentos em transição.

---

### 2.2. Cruzamento `clk × sys_clk` (Reset, Comandos de Controle e Flags de Status)

1. **Sequência de Reset Pós-Lock (`pll_locked` → `sys_rst_n`):**
   * O sinal `pll_locked` é sincronizado ao domínio `sys_clk` por um sincronizador de dois flip-flops (`pll_locked_sys_ff1` e `pll_locked_sys_ff2`).
   * Após `pll_locked_sys_ff2 == 1`, um contador de 4 bits (`post_lock_cnt_q`) aguarda 8 ciclos estáveis de `sys_clk` antes de liberar `sys_rst_n = 1'b1`.

2. **Direção `clk` → `sys_clk` (Disparo `START` e Configuração):**
   * **Pulso `START`:** O pulso de 1 ciclo `cmd_start_pulse` gerado em `clk` (ao escrever `1` em `AES_CONTROL[0]`) atravessa para `sys_clk` através de dois flip-flops de sincronização (`start_sys_ff1` e `start_sys_ff2`) seguidos de um detector de borda de subida (`start_sys_pulse = start_sys_ff2 && !start_sys_prev`).
   * **Barramentos de Configuração (`KEY`, `IV`, `COUNTER`, `MODE`, `DECRYPT`, `NUM_BLOCKS`):** Pelo modelo de programação (Passos 4 a 9 e 11), todos os registradores de configuração são escritos via SPI **antes** da escrita de `START` e permanecem estáticos quando `start_sys_pulse` dispara o *snapshot* atômico (`cap_*_q`) no domínio `sys_clk`. Por serem quasi-estáticos no instante da captura, não há risco de incoerência multi-bit.

3. **Direção `sys_clk` → `clk` (`BUSY`, `DONE`, `ERROR` e `BLOCKS_DONE`):**
   * As flags de estado geradas em `sys_clk` (`ctrl_busy_sys`, `ctrl_done_sys`, `ctrl_error_sys` e `blocks_done_sys`) são amostradas no domínio `clk` por registradores sincronizadores de dois estágios (`*_clk_ff1` e `*_clk_ff2`) antes de serem lidas via `AES_STATUS` (`0x0C`).
   * Além disso, `DONE` e `ERROR` permanecem retidos (*sticky*) após o término da operação até o próximo `START` válido, garantindo leitura determinística via SPI.

---

### 2.3. Cruzamento `mem_clk × sys_clk` (Troca de *Ownership* da Memória Compartilhada)
* **Arquitetura de Arbitragem:** A memória `minisoc_memory` ($1024 \times 32$ bits) é *single-port* síncrona e recebe apenas um clock ativo por vez (`active_mem_clk = mem_sel_aes ? sys_clk : mem_clk`), controlado pelo bit `MEM_SEL_AES` (`SYSTEM_CONTROL[0]`).
* **Protocolo de Comutação (Passos 8, 10, 13 e 14):**
  * Quando `MEM_SEL_AES == 0`, o acesso pertence exclusivamente ao domínio `mem_clk` (host externo), e a porta interna do AES permanece desabilitada (`aes_mem_en == 0`).
  * Antes de disparar `START`, o host transfere a posse para o AES (`MEM_SEL_AES = 1`), desabilitando o acesso externo (`ext_mem_en = !mem_sel_aes && !ctrl_busy_clk_ff2`).
  * Somente após `DONE == 1` e `BUSY == 0` (Passo 12), o host retorna `MEM_SEL_AES = 0` (Passo 13) para ler os resultados via `mem_clk`.
* **Justificativa de Segurança:** Como a troca de `MEM_SEL_AES` ocorre exclusivamente com o motor AES ocioso (`BUSY == 0`) e fora de transações ativas em `mem_clk`, não há acessos simultâneos nem disputa de barramento entre `mem_clk` e `sys_clk`. (Para implementação física em silício, o multiplexador de clock `active_mem_clk` deve ser mapeado para uma célula dedicada de *clock gating/mux glitch-free*.)

---

## 3. Resumo de Conformidade CDC

| Cruzamento | Mecanismo Empregado | Status |
| :--- | :--- | :--- |
| `spi_sclk × clk` | Enquadramento por `spi_cs_n` + protocolo de leitura SPI em duas fases (`NOP`) | **Conforme / Justificado** |
| `clk × sys_clk` (Reset / PLL Lock) | Sincronizador 2-FF (`pll_locked_sys_ff1/2`) + contador de 8 ciclos pós-lock | **Conforme / Justificado** |
| `clk × sys_clk` (Comando `START` / Config) | Sincronizador 2-FF + detector de borda (`start_sys_pulse`) + dados quasi-estáticos no `START` | **Conforme / Justificado** |
| `sys_clk × clk` (Status `AES_STATUS`) | Registradores sincronizadores 2-FF (`*_clk_ff1/2`) + flags *sticky* até novo `START` | **Conforme / Justificado** |
| `mem_clk × sys_clk` (Memória $1024 \times 32$) | Exclusão mútua temporal via `MEM_SEL_AES` com AES ocioso | **Conforme / Justificado** |

**Conclusão:** Nenhuma violação de CDC sem justificativa técnica foi encontrada na baseline **RTL v1.0**.