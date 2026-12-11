// ============================================================================
// syn/bb_stubs.sv - Stubs de caixa-preta (black-box) para sintese inicial DC
// ============================================================================
module minisoc_pll_mock (
    input  logic        clkin,
    input  logic        rst_n,
    input  logic        enable,
    input  logic [1:0]  pll_div_sel,
    output logic        clkout,
    output logic        locked
);
endmodule

module minisoc_memory #(
    parameter int DEPTH  = 1024,
    parameter int ADDR_W = 10
) (
    input  logic              clk,
    input  logic              rst_n,

    input  logic              ext_en,
    input  logic              ext_we,
    input  logic [ADDR_W-1:0] ext_addr,
    input  logic [31:0]       ext_wdata,
    output logic [31:0]       ext_rdata,

    input  logic              aes_en,
    input  logic              aes_we,
    input  logic [ADDR_W-1:0] aes_addr,
    input  logic [31:0]       aes_wdata,
    output logic [31:0]       aes_rdata,

    input  logic              mem_sel_aes
);
endmodule
