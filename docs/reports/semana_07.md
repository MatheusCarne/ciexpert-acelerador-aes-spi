# Relatório Técnico — Semana 7: Integração do Top-Level e Baseline RTL v1.0

* **Projeto:** Acelerador Criptográfico AES-128 via SPI (`ciexpert-acelerador-aes-spi`)
* **Especificação de Referência:** `DV_BlockGuide_MiniSoCAES_v1.0.0.pdf` (Seções 3, 4.2, 6, 7, 8, 9 e 11) e NIST FIPS-197
* **Módulos Integrados:**
  * `rtl/minisoc_top/minisoc_top.sv`
  * `rtl/minisoc_memory/minisoc_memory.sv`
  * `rtl/minisoc_spi/minisoc_spi.sv`
  * `rtl/minisoc_pll/minisoc_pll_mock.sv`
  * `rtl/minisoc_aes/*.sv` (`minisoc_aes_top.sv`, `minisoc_aes_dp.sv`, `minisoc_aes_key_exp.sv`, etc.)
* **Verificação e Relatórios:**
  * `tb/tb_semana07_e2e.sv` (teste ponta a ponta seguindo os 14 passos do modelo de programação da Seção 9)
  * `evidence/relatorio_lint_w07.md`
  * `evidence/relatorio_cdc_w07.md`
* **Simulador / Lint:** Synopsys VCS `X-2025.06-SP2_Full64` (`timescale 1ns/1ps`, `+lint=all`)
* **Tags / Baseline:** `rtl-v1.0` e `w07-top-integration-v1.0`

---

## 1. Resumo Executivo

Na **Semana 7**, concluímos a consolidação do `minisoc_top.sv` como **RTL v1.0** oficial do projeto, estabelecendo a linha de base (*baseline*) estável para as fases seguintes de verificação e fechamento físico/funcional.

Partindo da integração funcional validada na Semana 6, o trabalho desta etapa concentrou-se em garantir estrita conformidade estrutural, temporal e metodológica com o *Block Guide* (`v1.0.0`):

1. **Padronização exata das interfaces de topo (`minisoc_top.sv`, Seção 3):** Conexão dos quatro blocos principais do sistema (`minisoc_pll_mock`, `minisoc_spi`, `minisoc_memory` e `minisoc_aes_top`) e exposição dos nomes e larguras exatas das interfaces `CLK`, `RESET`, `SPI` e `MEMORY DATA`.
2. **Sequência segura de reset pós-lock do PLL (Seção 4.2):** Implementação de um reset sincronizado (`sys_rst_n`) para o domínio do sistema (`sys_clk` / núcleo AES) que permanece ativo até o travamento estável do PLL (`pll_locked`) e a passagem de 8 ciclos de estabilização, sem reset funcional destrutivo sobre a SRAM (`minisoc_memory`).
3. **Validação ponta a ponta nos 14 passos (Seção 9):** Criação e execução do testbench `tb/tb_semana07_e2e.sv`, cobrindo o fluxo operacional completo desde a liberação do reset e leitura de `VERSION` até o carregamento da memória via `mem_clk`, configuração via SPI, disparo de `START`, *polling* de `DONE` e leitura *in-place* do resultado FIPS-197.
4. **Análise formal de CDC (*Clock Domain Crossing*):** Mapeamento e documentação (`relatorio_cdc_w07.md`) dos cruzamentos `spi_sclk × clk`, `clk × sys_clk` (comando e status) e `mem_clk × sys_clk` (arbitragem exclusiva de *ownership* da memória).
5. **Saneamento de Lint e Versionamento:** Correção dos avisos de lint no RTL (`relatorio_lint_w07.md`) e publicação da entrega nas tags `rtl-v1.0` e `w07-top-integration-v1.0`.

---

## 2. O Que Foi Feito e Decisões Técnicas

### 2.1. Integração do `minisoc_top` e Interfaces de Topo (Seção 3)

O módulo `rtl/minisoc_top/minisoc_top.sv` foi refatorado para alinhar suas portas externas exatamente à tabela de interfaces da Seção 3 do *Block Guide*, substituindo os nomes provisórios utilizados nos testbenches das semanas anteriores (`clkin`, `ext_mem_*`, `pll_locked_o`):

| Grupo de Interface | Sinal | Direção | Largura | Descrição Técnica |
| :--- | :--- | :---: | :---: | :--- |
| **CLK** | `clk` | `input` | 1 | Clock de referência *always-on* de $2\text{ GHz}$ (alimenta SPI, PLL e banco de registradores). |
| **RESET** | `rst_n` | `input` | 1 | Reset global assíncrono ativo em nível baixo. |
| **SPI** | `spi_sclk` | `input` | 1 | Clock serial SPI Modo 0 (até $25\text{ MHz}$). |
| **SPI** | `spi_cs_n` | `input` | 1 | *Chip Select* ativo em nível baixo (emoldura quadros de 40 bits). |
| **SPI** | `spi_mosi` | `input` | 1 | Linha de dados mestre-para-escravo (*Master Out Slave In*). |
| **SPI** | `spi_miso` | `output` | 1 | Linha de dados escravo-para-mestre (*Master In Slave Out*). |
| **MEMORY DATA** | `mem_clk` | `input` | 1 | Clock da interface externa de memória (até $200\text{ MHz}$ quando `MEM_SEL_AES == 0`). |
| **MEMORY DATA** | `mem_i_data` | `input` | 32 | Barramento de dados de escrita na memória compartilhada. |
| **MEMORY DATA** | `mem_i_wr_en` | `input` | 1 | Habilitação de escrita síncrona na memória externa. |
| **MEMORY DATA** | `mem_i_addr` | `input` | 10 | Endereço de palavra ($0\dots 1023$) da memória compartilhada. |
| **MEMORY DATA** | `mem_o_data` | `output` | 32 | Barramento de dados lidos da memória compartilhada. |

**Justificativa:** A correspondência exata com a Seção 3 garante que o `minisoc_top` possa ser instanciado diretamente no ambiente do verificador parceiro sem adaptadores ou *wrappers* de renomeação de pinos.

---

### 2.2. Sequência de Reset Pós-Lock do PLL (Seção 4.2)

Para atender à Seção 4.2 do *Block Guide*, o domínio síncrono do sistema (`sys_clk`, gerado pelo `minisoc_pll_mock`) recebeu um circuito dedicado de liberação controlada de reset (`sys_rst_n`):

1. **Reset Inicial:** Enquanto `rst_n == 0`, o sinal `sys_rst_n` é mantido imediatamente em `0` (reset assíncrono, liberação síncrona).
2. **Sincronização do Lock:** Após `rst_n` subir para `1`, o sinal `pll_locked` é sincronizado para o domínio `sys_clk` por dois flip-flops em cascata (`pll_locked_sys_ff1` e `pll_locked_sys_ff2`), eliminando metaestabilidade na detecção do travamento do PLL.
3. **Janela de Estabilização:** Somente após `pll_locked_sys_ff2 == 1` o contador `post_lock_cnt_q` inicia a contagem de $8$ ciclos consecutivos de `sys_clk`. Ao atingir $8$, `sys_rst_n` é liberado para `1'b1`.
4. **Preservação da Memória:** Conforme a Seção 7.3, `minisoc_memory` permanece sem reset funcional no array de dados, garantindo que conteúdos pré-carregados não sejam perdidos durante reinicializações lógicas.

**Justificativa:** Impede que a FSM sequenciadora de blocos e o núcleo AES-128 iniciem operações durante transitórios de frequência ou instabilidade inicial do PLL.

---

### 2.3. Fluxo Operacional de 14 Passos (Seção 9) — `tb/tb_semana07_e2e.sv`

Foi desenvolvido o testbench `tb/tb_semana07_e2e.sv` reproduzindo fielmente a sequência de 14 passos do modelo de programação descrito na Seção 9:

* **Passo 1 — Inicialização e Reset:** Aplicação de `rst_n = 0` por $100\text{ ns}$ com `spi_cs_n = 1` e linhas de memória em repouso, seguida da liberação `rst_n = 1`.
* **Passo 2 — Identificação do Dispositivo:** Leitura via SPI do registrador `VERSION` (`0x0D`) utilizando o protocolo de duas fases (requisição de leitura seguida de quadro `NOP` em `0x3F`), confirmando `0x312e3030` (`"1.00"`).
* **Passo 3 — Habilitação e Travamento do PLL:** Escrita em `SYSTEM_CONTROL` (`0x0E = 0x0000_0002`, mantendo `MEM_SEL_AES = 0` e `PLL_EN = 1`) e *polling* em `SYSTEM_STATUS` (`0x0F`) até `locked == 1`.
* **Passo 4 — Carga da Chave (`KEY0`–`KEY3`):** Escrita da chave FIPS-197 de 128 bits (`2b7e1516_28aed2a6_abf71588_09cf4f3c`) nos endereços `0x00` a `0x03`.
* **Passo 5 — Carga do Vetor de Inicialização (`IV0`–`IV3`):** Escrita de `00010203_04050607_08090a0b_0c0d0e0f` nos endereços `0x04` a `0x07`.
* **Passo 6 — Carga do Contador (`COUNTER_HI` / `COUNTER_LO`):** Escrita nos endereços `0x08` e `0x09`.
* **Passo 7 — Quantidade de Blocos (`NUM_BLOCKS`):** Escrita de `1` no endereço `0x0A`.
* **Passo 8 — Carga dos Dados na Memória Externa:** Com `MEM_SEL_AES == 0`, escrita do bloco de entrada FIPS-197 (`3243f6a8_885a308d_313198a2_e0370734`) nos endereços `0..3` via `mem_clk`.
* **Passo 9 — Configuração de Controle (`AES_CONTROL`):** Escrita em `0x0B` selecionando modo `ECB` (`3'b000`), operação de cifragem (`DECRYPT = 1`) e `START = 0` (`0x0000_0002`).
* **Passo 10 — Transferência de Posse da Memória:** Escrita em `SYSTEM_CONTROL` (`0x0E = 0x0000_0003`), passando `MEM_SEL_AES = 1` para o acelerador.
* **Passo 11 — Disparo da Operação (`START`):** Escrita em `AES_CONTROL` (`0x0B = 0x0000_0003`), gerando pulso único (`write-one-pulse`) e realizando o *snapshot* atômico de todos os parâmetros.
* **Passo 12 — *Polling* de Conclusão (`AES_STATUS`):** Leitura contínua de `0x0C` até `DONE == 1` (`bit 1`), verificando `ERROR == 0` (`bit 2`) e `BLOCKS_DONE == 1` (`AES_STATUS = 0x0000_0102`).
* **Passo 13 — Devolução da Posse da Memória:** Escrita em `SYSTEM_CONTROL` (`0x0E = 0x0000_0002`), retornando `MEM_SEL_AES = 0` ao domínio externo.
* **Passo 14 — Leitura e Verificação do Resultado:** Leitura *in-place* dos endereços `0..3` via `mem_clk` e comparação bit a bit com o texto cifrado esperado pela norma FIPS-197 (`3925841d_02dc09fb_dc118597_196a0b32`).

---

### 2.4. Análise de CDC (*Clock Domain Crossing*)

A arquitetura multiclock do `minisoc_top` foi auditada e documentada em `relatorio_cdc_w07.md`, cobrindo os três cruzamentos entre domínios assíncronos/independentes:

1. **`spi_sclk × clk` (Interface Serial vs. Domínio *Always-On*):**
   * O deslocamento de bits ocorre no domínio `spi_sclk` emoldurado por `spi_cs_n` (ativo em nível baixo).
   * A transferência do comando/dado de escrita para o banco de registradores ocorre somente após a recepção completa do quadro de 40 bits, com o sinal de seleção estável.
   * No sentido de leitura, o protocolo SPI exige duas transações consecutivas (comando de leitura seguido de `NOP`), garantindo que `reg_rdata_i` já esteja capturado e estável no domínio `clk` antes de ser serializado em `spi_miso`.
2. **`clk × sys_clk` (Comandos de Controle e Flags de Status):**
   * **Caminho de comando (`clk` → `sys_clk`):** O pulso `cmd_start_pulse` gerado em `clk` atravessa um sincronizador de dois flip-flops (`start_sys_ff1`, `start_sys_ff2`) e um detector de borda de subida (`start_sys_pulse`) em `sys_clk`. Todos os registradores de configuração (`KEY`, `IV`, `COUNTER`, `MODE`, `DECRYPT`, `NUM_BLOCKS`) já foram escritos via SPI antes do `START` e permanecem estáticos durante a captura.
   * **Caminho de status (`sys_clk` → `clk`):** Os sinais `ctrl_busy_sys`, `ctrl_done_sys`, `ctrl_error_sys` e `blocks_done_sys` são amostrados no domínio `clk` por registradores de dois estágios (`*_clk_ff1`, `*_clk_ff2`), evitando metaestabilidade durante leituras de `AES_STATUS` via SPI.
3. **`mem_clk × sys_clk` (Troca de *Ownership* da Memória Compartilhada):**
   * `minisoc_memory` é uma SRAM *single-port* síncrona cujo clock ativo (`active_mem_clk`) e sinais de controle são multiplexados exclusivamente por `mem_sel_aes` (`0` = `mem_clk` externo; `1` = `sys_clk` do AES).
   * A comutação de `mem_sel_aes` é realizada por software/host somente nos passos 10 e 13 do protocolo (com o núcleo AES ocioso e sem transações externas ativas), garantindo exclusão mútua temporal e ausência de contenção entre os dois domínios de clock.

---

### 2.5. Correções Aplicadas e Saneamento de Lint

* **Alinhamento de Testbench:** Substituição das conexões legadas pelos sinais oficiais da Seção 3 no `tb/tb_semana07_e2e.sv`, eliminando os erros `Error-[UPIMI-E]` e `Lint-[TFIPC-L]`.
* **Eliminação de Avisos de Lint no RTL:**
  * Em `rtl/minisoc_memory/minisoc_memory.sv`, o sinal `rst_n` (mantido na assinatura do módulo por padronização, porém sem atuação funcional na SRAM) foi atribuído a `_unused_rst_n`, eliminando o aviso `Lint-[UI] Unused input`.
  * Em `rtl/minisoc_top/minisoc_top.sv`, o ramo `default: ;` do decodificador de escrita foi alterado para `default: begin end`, eliminando o aviso `Lint-[NS] Null statement` no código sintetizável.
* **Relatórios Gerados:** Publicação de `relatorio_lint_w07.md` e `relatorio_cdc_w07.md` no repositório para entrega ao verificador parceiro.

---

## 3. Evidências de Simulação e Lint (Synopsys VCS)

### 3.1. Compilação com `+lint=all` e Execução Ponta a Ponta (`tb/tb_semana07_e2e.sv`)

```text
Compiler version X-2025.06-SP2_Full64; Runtime version X-2025.06-SP2_Full64;  Dec  9 15:11 2026
[STEP 1] Reset liberado @ 100000
[STEP 2] VERSION = 0x312e3030
[STEP 3] PLL travado (SYSTEM_STATUS=0x00000001) @ 10875000
[STEP 8] Bloco de entrada gravado via mem_clk
[STEP 11] START disparado @ 40040000
[STEP 12] Operacao concluida: AES_STATUS=0x00000102 @ 44490000
[STEP 14] Saida lida: 3925841d 02dc09fb dc118597 196a0b32
[ALL PASS] Semana 7 E2E (14 passos + reset pos-PLL + interfaces Seção 3) validado!
$finish called from file "tb/tb_semana07_e2e.sv", line 201.
$finish at simulation time             46675000
           V C S   S i m u l a t i o n   R e p o r t
Time: 46675000 ps
CPU Time:      0.490 seconds;       Data structure size:   0.1Mb
```

---

## 4. Checklist de Aceite da Semana 7 (Baseline RTL v1.0)

* [x] **`minisoc_top` e Interfaces de Topo (Seção 3):** Os quatro blocos (`minisoc_pll_mock`, `minisoc_spi`, `minisoc_memory`, `minisoc_aes_top`) estão conectados e as interfaces `CLK`, `RESET`, `SPI` e `MEMORY DATA` possuem os mesmos nomes e larguras do *Block Guide*.
* [x] **Sequência de Reset (Seção 4.2):** O domínio do sistema (`sys_clk`) permanece em reset (`sys_rst_n = 0`) até o travamento do PLL (`pll_locked`) sincronizado e a passagem de 8 ciclos de estabilização, sem reset destrutivo na memória.
* [x] **Teste Ponta a Ponta (Seção 9):** Os 14 passos do modelo de programação (memória $\rightarrow$ configuração $\rightarrow$ PLL $\rightarrow$ `START` $\rightarrow$ `DONE` $\rightarrow$ leitura) foram executados e validados com `[ALL PASS]`.
* [x] **Análise de CDC e Lint:** Cruzamentos `spi_sclk × clk`, `clk × sys_clk` e `mem_clk × sys_clk` documentados em `relatorio_cdc_w07.md` sem violações injustificadas; RTL limpo de erros e avisos em `relatorio_lint_w07.md`.
* [x] **Entrega e Versionamento:** Baseline consolidada no repositório sob as tags `rtl-v1.0` e `w07-top-integration-v1.0` para uso nas fases seguintes.
