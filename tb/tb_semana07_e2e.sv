`timescale 1ns/1ps

module tb_semana07_e2e;
    logic        clk;
    logic        rst_n;
    logic        spi_sclk;
    logic        spi_cs_n;
    logic        spi_mosi;
    logic        spi_miso;
    logic        mem_clk;
    logic [31:0] mem_i_data;
    logic        mem_i_wr_en;
    logic [9:0]  mem_i_addr;
    logic [31:0] mem_o_data;

    minisoc_top #(
        .MEM_DEPTH  (1024),
        .MEM_ADDR_W (10)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .spi_sclk    (spi_sclk),
        .spi_cs_n    (spi_cs_n),
        .spi_mosi    (spi_mosi),
        .spi_miso    (spi_miso),
        .mem_clk     (mem_clk),
        .mem_i_data  (mem_i_data),
        .mem_i_wr_en (mem_i_wr_en),
        .mem_i_addr  (mem_i_addr),
        .mem_o_data  (mem_o_data)
    );

    // Clock de referencia de 2 GHz (periodo 0.5 ns)
    initial begin
        clk = 1'b0;
        forever #0.25ns clk = ~clk;
    end

    // Clock externo de memoria (ex.: 100 MHz -> periodo 10 ns)
    initial begin
        mem_clk = 1'b0;
        forever #5ns mem_clk = ~mem_clk;
    end

    task automatic spi_send_40(input logic [39:0] frame, output logic [39:0] rx_frame);
        int i;
        rx_frame = 40'd0;
        spi_cs_n = 1'b0;
        for (i = 39; i >= 0; i--) begin
            spi_mosi = frame[i];
            #25ns;
            spi_sclk = 1'b1;
            #25ns;
            rx_frame[i] = spi_miso;
            spi_sclk = 1'b0;
        end
        #25ns;
        spi_cs_n = 1'b1;
        #50ns;
    endtask

    task automatic spi_write(input logic [5:0] addr, input logic [31:0] data);
        logic [39:0] tx, rx;
        tx = {1'b1, addr, 1'b0, data};
        spi_send_40(tx, rx);
    endtask

    task automatic spi_read(input logic [5:0] addr, output logic [31:0] data);
        logic [39:0] tx, rx, nop_tx;
        tx     = {1'b0, addr, 1'b0, 32'h0};
        nop_tx = {1'b0, 6'h3F, 1'b0, 32'h0};
        spi_send_40(tx, rx);
        #100ns;
        spi_send_40(nop_tx, rx);
        data = rx[31:0];
    endtask

    task automatic ext_mem_write(input logic [9:0] addr, input logic [31:0] data);
        @(posedge mem_clk);
        mem_i_addr  <= addr;
        mem_i_data  <= data;
        mem_i_wr_en <= 1'b1;
        @(posedge mem_clk);
        mem_i_wr_en <= 1'b0;
        @(posedge mem_clk);
    endtask

    task automatic ext_mem_read(input logic [9:0] addr, output logic [31:0] data);
        @(posedge mem_clk);
        mem_i_addr  <= addr;
        mem_i_wr_en <= 1'b0;
        @(posedge mem_clk);
        @(posedge mem_clk);
        data = mem_o_data;
    endtask

    initial begin
        logic [31:0] rd_val;
        logic [31:0] out_w [0:3];
        int timeout;

        // Passo 1: Reset global ativo em baixo e sinais iniciais
        rst_n       = 1'b0;
        spi_sclk    = 1'b0;
        spi_cs_n    = 1'b1;
        spi_mosi    = 1'b0;
        mem_i_data  = 32'd0;
        mem_i_wr_en = 1'b0;
        mem_i_addr  = 10'd0;

        #100ns;
        rst_n = 1'b1;
        $display("[STEP 1] Reset liberado @ %0t", $time);

        // Passo 2: Ler VERSION (0x0D) e SYSTEM_STATUS (0x0F) via SPI
        spi_read(6'h0D, rd_val);
        $display("[STEP 2] VERSION = 0x%08h", rd_val);
        if (rd_val !== 32'h312e3030)
            $fatal(1, "[FAIL] VERSION inesperado: 0x%08h", rd_val);

        // Passo 3: Habilitar PLL (PLL_EN=1, MEM_SEL_AES=0 -> 0x02) e aguardar lock
        spi_write(6'h0E, 32'h0000_0002);
        timeout = 0;
        do begin
            #200ns;
            spi_read(6'h0F, rd_val);
            timeout++;
            if (timeout > 200)
                $fatal(1, "[FAIL] Timeout aguardando PLL lock");
        end while (rd_val[0] !== 1'b1);
        $display("[STEP 3] PLL travado (SYSTEM_STATUS=0x%08h) @ %0t", rd_val, $time);

        // Passo 4: Escrever KEY (0x00..0x03)
        spi_write(6'h00, 32'h2b7e1516);
        spi_write(6'h01, 32'h28aed2a6);
        spi_write(6'h02, 32'habf71588);
        spi_write(6'h03, 32'h09cf4f3c);

        // Passo 5: Escrever IV (0x04..0x07)
        spi_write(6'h04, 32'h00010203);
        spi_write(6'h05, 32'h04050607);
        spi_write(6'h06, 32'h08090a0b);
        spi_write(6'h07, 32'h0c0d0e0f);

        // Passo 6: Escrever COUNTER_HI / COUNTER_LO (0x08..0x09)
        spi_write(6'h08, 32'h00000000);
        spi_write(6'h09, 32'h00000001);

        // Passo 7: Escrever NUM_BLOCKS = 1 (0x0A)
        spi_write(6'h0A, 32'h00000001);

        // Passo 8: Carregar bloco de entrada na memoria externa (MEM_SEL_AES=0, via mem_clk)
        ext_mem_write(10'd0, 32'h3243f6a8);
        ext_mem_write(10'd1, 32'h885a308d);
        ext_mem_write(10'd2, 32'h313198a2);
        ext_mem_write(10'd3, 32'he0370734);
        $display("[STEP 8] Bloco de entrada gravado via mem_clk");

        // Passo 9: Configurar AES_CONTROL (ECB=3'b000, DECRYPT=1 [cifrar], START=0 -> 0x02)
        spi_write(6'h0B, 32'h0000_0002);

        // Passo 10: Transferir posse da memoria para o AES (MEM_SEL_AES=1, PLL_EN=1 -> 0x03)
        spi_write(6'h0E, 32'h0000_0003);

        // Passo 11: Disparar START (write-one-pulse: DECRYPT=1, START=1 -> 0x03)
        spi_write(6'h0B, 32'h0000_0003);
        $display("[STEP 11] START disparado @ %0t", $time);

        // Passo 12: Polling em AES_STATUS (0x0C) ate DONE (bit 1) e ERROR == 0
        timeout = 0;
        do begin
            #200ns;
            spi_read(6'h0C, rd_val);
            timeout++;
            if (timeout > 2000)
                $fatal(1, "[FAIL] Timeout aguardando DONE em AES_STATUS=0x%08h", rd_val);
        end while (rd_val[1] !== 1'b1);
        $display("[STEP 12] Operacao concluida: AES_STATUS=0x%08h @ %0t", rd_val, $time);

        if (rd_val[2] !== 1'b0)
            $fatal(1, "[FAIL] ERROR inesperado em AES_STATUS=0x%08h", rd_val);

        // Passo 13: Devolver memoria ao host (MEM_SEL_AES=0, PLL_EN=1 -> 0x02)
        spi_write(6'h0E, 32'h0000_0002);

        // Passo 14: Ler resultado in-place da memoria via mem_clk e conferir FIPS-197
        ext_mem_read(10'd0, out_w[0]);
        ext_mem_read(10'd1, out_w[1]);
        ext_mem_read(10'd2, out_w[2]);
        ext_mem_read(10'd3, out_w[3]);

        $display("[STEP 14] Saida lida: %08h %08h %08h %08h", out_w[0], out_w[1], out_w[2], out_w[3]);
        if (out_w[0] !== 32'h3925841d ||
            out_w[1] !== 32'h02dc09fb ||
            out_w[2] !== 32'hdc118597 ||
            out_w[3] !== 32'h196a0b32) begin
            $fatal(1, "[FAIL] Resultado divergente do esperado FIPS-197");
        end

        $display("[ALL PASS] Semana 7 E2E (14 passos + reset pos-PLL + interfaces Seção 3) validado!");
        $finish;
    end
endmodule
