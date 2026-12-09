# Relatório de Lint — Semana 7 (Baseline RTL v1.0)

* **Projeto:** Acelerador Criptográfico AES-128 via SPI (`ciexpert-acelerador-aes-spi`)
* **Especificação de Referência:** `DV_BlockGuide_MiniSoCAES_v1.0.0.pdf`
* **Ferramenta / Flags:** Synopsys VCS `X-2025.06-SP2_Full64` (`-sverilog -full64 -timescale=1ns/1ps +lint=all`)
* **Baseline / Tags:** `rtl-v1.0` e `w07-top-integration-v1.0`

---

## 1. Escopo Analisado

Todos os módulos RTL sintetizáveis integrados no top-level `minisoc_top` foram submetidos à análise estática de lint do Synopsys VCS:

* `rtl/minisoc_top/minisoc_top.sv`
* `rtl/minisoc_memory/minisoc_memory.sv`
* `rtl/minisoc_spi/minisoc_spi.sv`
* `rtl/minisoc_pll/minisoc_pll_mock.sv`
* `rtl/minisoc_aes/minisoc_aes_top.sv`
* `rtl/minisoc_aes/minisoc_aes_dp.sv`
* `rtl/minisoc_aes/minisoc_aes_key_exp.sv`
* `rtl/minisoc_aes/minisoc_aes_key_exp_round.sv`
* `rtl/minisoc_aes/minisoc_aes_add_round_key.sv`
* `rtl/minisoc_aes/minisoc_aes_sub_bytes.sv`
* `rtl/minisoc_aes/minisoc_aes_inv_sub_bytes.sv`
* `rtl/minisoc_aes/minisoc_aes_shift_rows.sv`
* `rtl/minisoc_aes/minisoc_aes_inv_shift_rows.sv`
* `rtl/minisoc_aes/minisoc_aes_mix_columns.sv`
* `rtl/minisoc_aes/minisoc_aes_inv_mix_columns.sv`
* `rtl/minisoc_aes/minisoc_aes_sbox.sv`
* `rtl/minisoc_aes/minisoc_aes_inv_sbox.sv`

---

## 2. Problemas Identificados e Correções Aplicadas

Durante a rodada inicial de `+lint=all` sobre o `minisoc_top` integrado, foram identificados dois avisos no código RTL, ambos corrigidos antes do fechamento da baseline `rtl-v1.0`:

| Código do Aviso | Arquivo / Linha | Causa Raiz | Correção Aplicada | Status |
| :--- | :--- | :--- | :--- | :--- |
| `Lint-[UI] Unused input` | `rtl/minisoc_memory/minisoc_memory.sv` (porta `rst_n`) | Conforme a Seção 7.3 do *Block Guide*, a SRAM $1024 \times 32$ não possui reset funcional, deixando a entrada `rst_n` sem leitura interna. | Mantida a porta `rst_n` na assinatura padrão do módulo e atribuída a um sinal interno de consumo explícito (`_unused_rst_n`), eliminando o aviso sem alterar o comportamento sem reset da memória. | **Resolvido** |
| `Lint-[NS] Null statement` | `rtl/minisoc_top/minisoc_top.sv` (decodificador `case (reg_addr)`) | Uso de instrução vazia `default: ;` no bloco sequencial de escrita de registradores. | Substituído `default: ;` por bloco explícito `default: begin end`. | **Resolvido** |

---

## 3. Avisos Restantes (Apenas em Testbench)

Após as correções acima:
* **Módulos RTL (`rtl/**/*.sv`):** **0 erros** e **0 avisos** de lint.
* **Testbench (`tb/tb_semana07_e2e.sv`):** Os avisos `Lint-[NS] Null statement` reportados referem-se exclusivamente a comandos de temporização comportamental (`#25ns;`, `#50ns;`, `#100ns;`, `#200ns;` e `@(posedge mem_clk);`) inerentes à geração de estímulos de simulação, não afetando o RTL sintetizável.

---

## 4. Conclusão

O código RTL da baseline **v1.0** (`rtl-v1.0` / `w07-top-integration-v1.0`) compila e elabora limpo sob `+lint=all` no Synopsys VCS, estando apto para entrega ao verificador parceiro e uso nas fases seguintes do projeto.