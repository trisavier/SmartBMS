//============================================================================
// Smart BMS IC — Top-Level SoC Module
//
// Description: Integrates PicoRV32 (RV32IM) CPU core with APB3 bus
//              subsystem. Implements:
//              - PicoRV32 native memory interface → APB bridge
//              - SRAM (instruction + data, 64KB)
//              - APB interconnect to 4 peripheral slaves
//
// Memory Map:
//   0x0000_0000 — 0x0003_FFFF : SRAM (256KB)
//   0x4000_1000 — 0x4000_1FFF : BMS Frontend
//   0x4000_2000 — 0x4000_2FFF : Security Engine
//   0x4000_3000 — 0x4000_3FFF : NFC Interface
//   0x4000_4000 — 0x4000_4FFF : AI/MAC Unit
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

`include "apb_pkg.vh"

module top (
    input  wire        clk,
    input  wire        resetn,
    output wire        trap,

    // ── External AFE SPI signals ──
    output wire        afe_sclk,
    output wire        afe_mosi,
    input  wire        afe_miso,
    output wire        afe_cs_n,

    // ── External Secure Element I2C ──
    inout  wire        se_scl,
    inout  wire        se_sda,

    // ── External NFC Controller ──
    output wire        nfc_tx_req,
    output wire [7:0]  nfc_tx_data,
    output wire        nfc_tx_valid,
    input  wire [7:0]  nfc_rx_data,
    input  wire        nfc_rx_valid,
    input  wire        nfc_done,
    input  wire        nfc_error
);

    //====================================================================
    // PicoRV32 CPU Core Signals
    //====================================================================
    wire        mem_valid;
    wire        mem_instr;
    wire        mem_ready;
    wire [31:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [ 3:0] mem_wstrb;
    wire [31:0] mem_rdata;

    // Look-ahead (unused in this design)
    wire        mem_la_read;
    wire        mem_la_write;
    wire [31:0] mem_la_addr;
    wire [31:0] mem_la_wdata;
    wire [ 3:0] mem_la_wstrb;

    // IRQ
    wire [31:0] irq;
    wire [31:0] eoi;

    // Trace (unused)
    wire        trace_valid;
    wire [35:0] trace_data;

    //====================================================================
    // Memory Bus Signals
    //====================================================================
    reg         sram_ready;
    reg  [31:0] sram_rdata;

    reg         apb_ready;
    reg  [31:0] apb_rdata;

    //====================================================================
    // Address Decode — SRAM vs APB region
    //====================================================================
    wire is_sram_access = mem_valid && (mem_addr[31:16] == 16'h0000);
    wire is_apb_access  = mem_valid && (mem_addr[31:16] == 16'h4000);

    //====================================================================
    // Read data mux back to CPU
    //====================================================================
    assign mem_ready = is_sram_access ? sram_ready :
                       is_apb_access  ? apb_ready  :
                       mem_valid;    // Unmapped: ack immediately (bus error)

    assign mem_rdata = is_sram_access ? sram_rdata :
                       is_apb_access  ? apb_rdata  :
                       32'hDEAD_BEEF;

    // No IRQ sources connected yet
    assign irq = 32'h0;

    //====================================================================
    // PicoRV32 CPU Core — RV32IM Configuration
    //====================================================================
    picorv32 #(
        .ENABLE_COUNTERS     (1),
        .ENABLE_COUNTERS64   (0),
        .ENABLE_REGS_16_31   (1),
        .ENABLE_REGS_DUALPORT(1),
        .LATCHED_MEM_RDATA   (0),
        .TWO_STAGE_SHIFT     (1),
        .BARREL_SHIFTER      (`PICORV32_BARREL_SHIFTER),
        .TWO_CYCLE_COMPARE   (0),
        .TWO_CYCLE_ALU       (0),
        .COMPRESSED_ISA      (`PICORV32_COMPRESSED_ISA),
        .CATCH_MISALIGN      (1),
        .CATCH_ILLINSN       (1),
        .ENABLE_PCPI         (0),
        .ENABLE_MUL          (`PICORV32_ENABLE_MUL),
        .ENABLE_FAST_MUL     (0),
        .ENABLE_DIV          (`PICORV32_ENABLE_DIV),
        .ENABLE_IRQ          (`PICORV32_ENABLE_IRQ),
        .ENABLE_IRQ_QREGS    (1),
        .ENABLE_IRQ_TIMER    (1),
        .ENABLE_TRACE        (0),
        .REGS_INIT_ZERO      (1),
        .PROGADDR_RESET      (32'h0000_0000),
        .PROGADDR_IRQ        (32'h0000_0010),
        .STACKADDR           (`PICORV32_STACKADDR)
    ) u_cpu (
        .clk       (clk),
        .resetn    (resetn),
        .trap      (trap),

        .mem_valid  (mem_valid),
        .mem_instr  (mem_instr),
        .mem_ready  (mem_ready),
        .mem_addr   (mem_addr),
        .mem_wdata  (mem_wdata),
        .mem_wstrb  (mem_wstrb),
        .mem_rdata  (mem_rdata),

        .mem_la_read  (mem_la_read),
        .mem_la_write (mem_la_write),
        .mem_la_addr  (mem_la_addr),
        .mem_la_wdata (mem_la_wdata),
        .mem_la_wstrb (mem_la_wstrb),

        // PCPI — not used
        .pcpi_wr    (1'b0),
        .pcpi_rd    (32'b0),
        .pcpi_wait  (1'b0),
        .pcpi_ready (1'b0),

        // IRQ
        .irq (irq),
        .eoi (eoi),

        // Trace
        .trace_valid (trace_valid),
        .trace_data  (trace_data)
    );

    //====================================================================
    // SRAM — 64KB (16K x 32-bit words)
    //====================================================================
    localparam SRAM_WORDS = 16384;  // 64KB / 4 bytes

    reg [31:0] sram [0:SRAM_WORDS-1];

    // Initialize SRAM from hex file (for testbench firmware loading)
    `ifdef SIMULATION
    initial begin
        $readmemh("firmware.hex", sram);
    end
    `endif

    // SRAM read/write — single-cycle access
    always @(posedge clk) begin
        sram_ready <= 1'b0;
        if (is_sram_access && !sram_ready) begin
            sram_ready <= 1'b1;
            sram_rdata <= sram[mem_addr[15:2]];
            if (mem_wstrb[0]) sram[mem_addr[15:2]][ 7: 0] <= mem_wdata[ 7: 0];
            if (mem_wstrb[1]) sram[mem_addr[15:2]][15: 8] <= mem_wdata[15: 8];
            if (mem_wstrb[2]) sram[mem_addr[15:2]][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) sram[mem_addr[15:2]][31:24] <= mem_wdata[31:24];
        end
    end

    //====================================================================
    // PicoRV32 Native → APB3 Bridge
    //====================================================================
    // APB state machine: IDLE → SETUP → ACCESS
    localparam APB_IDLE   = 2'd0;
    localparam APB_SETUP  = 2'd1;
    localparam APB_ACCESS = 2'd2;

    reg  [1:0] apb_state;
    reg [31:0] apb_paddr;
    reg        apb_pwrite;
    reg [31:0] apb_pwdata;
    reg [ 3:0] apb_pstrb;
    reg        apb_psel;
    reg        apb_penable;

    wire [31:0] apb_prdata_mux;
    wire        apb_pready_mux;
    wire        apb_pslverr_mux;

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            apb_state   <= APB_IDLE;
            apb_psel    <= 1'b0;
            apb_penable <= 1'b0;
            apb_ready   <= 1'b0;
            apb_rdata   <= 32'h0;
            apb_paddr   <= 32'h0;
            apb_pwrite  <= 1'b0;
            apb_pwdata  <= 32'h0;
            apb_pstrb   <= 4'h0;
        end else begin
            apb_ready <= 1'b0;

            case (apb_state)
                APB_IDLE: begin
                    if (is_apb_access && !apb_ready) begin
                        // Latch transaction info
                        apb_paddr  <= mem_addr;
                        apb_pwrite <= |mem_wstrb;
                        apb_pwdata <= mem_wdata;
                        apb_pstrb  <= mem_wstrb;
                        apb_psel   <= 1'b1;
                        apb_penable <= 1'b0;
                        apb_state  <= APB_SETUP;
                    end
                end

                APB_SETUP: begin
                    // SETUP → ACCESS: assert PENABLE
                    apb_penable <= 1'b1;
                    apb_state   <= APB_ACCESS;
                end

                APB_ACCESS: begin
                    // Wait for PREADY from slave
                    if (apb_pready_mux) begin
                        apb_rdata   <= apb_prdata_mux;
                        apb_ready   <= 1'b1;
                        apb_psel    <= 1'b0;
                        apb_penable <= 1'b0;
                        apb_state   <= APB_IDLE;
                    end
                end

                default: begin
                    apb_state <= APB_IDLE;
                end
            endcase
        end
    end

    //====================================================================
    // APB Interconnect — 4 Slaves
    //====================================================================
    // Per-slave wires
    wire [31:0] paddr_s  [0:3];
    wire        psel_s   [0:3];
    wire        penable_s[0:3];
    wire        pwrite_s [0:3];
    wire [31:0] pwdata_s [0:3];
    wire [ 3:0] pstrb_s  [0:3];
    wire [31:0] prdata_s [0:3];
    wire        pready_s [0:3];
    wire        pslverr_s[0:3];

    apb_interconnect u_apb_ic (
        .PCLK     (clk),
        .PRESETn  (resetn),

        // Master port (from bridge)
        .PADDR    (apb_paddr),
        .PSEL     (apb_psel),
        .PENABLE  (apb_penable),
        .PWRITE   (apb_pwrite),
        .PWDATA   (apb_pwdata),
        .PSTRB    (apb_pstrb),
        .PRDATA   (apb_prdata_mux),
        .PREADY   (apb_pready_mux),
        .PSLVERR  (apb_pslverr_mux),

        // Slave 0 — BMS Frontend
        .PADDR_S0   (paddr_s[0]),
        .PSEL_S0    (psel_s[0]),
        .PENABLE_S0 (penable_s[0]),
        .PWRITE_S0  (pwrite_s[0]),
        .PWDATA_S0  (pwdata_s[0]),
        .PSTRB_S0   (pstrb_s[0]),
        .PRDATA_S0  (prdata_s[0]),
        .PREADY_S0  (pready_s[0]),
        .PSLVERR_S0 (pslverr_s[0]),

        // Slave 1 — Security Engine
        .PADDR_S1   (paddr_s[1]),
        .PSEL_S1    (psel_s[1]),
        .PENABLE_S1 (penable_s[1]),
        .PWRITE_S1  (pwrite_s[1]),
        .PWDATA_S1  (pwdata_s[1]),
        .PSTRB_S1   (pstrb_s[1]),
        .PRDATA_S1  (prdata_s[1]),
        .PREADY_S1  (pready_s[1]),
        .PSLVERR_S1 (pslverr_s[1]),

        // Slave 2 — NFC Interface
        .PADDR_S2   (paddr_s[2]),
        .PSEL_S2    (psel_s[2]),
        .PENABLE_S2 (penable_s[2]),
        .PWRITE_S2  (pwrite_s[2]),
        .PWDATA_S2  (pwdata_s[2]),
        .PSTRB_S2   (pstrb_s[2]),
        .PRDATA_S2  (prdata_s[2]),
        .PREADY_S2  (pready_s[2]),
        .PSLVERR_S2 (pslverr_s[2]),

        // Slave 3 — AI/MAC Unit
        .PADDR_S3   (paddr_s[3]),
        .PSEL_S3    (psel_s[3]),
        .PENABLE_S3 (penable_s[3]),
        .PWRITE_S3  (pwrite_s[3]),
        .PWDATA_S3  (pwdata_s[3]),
        .PSTRB_S3   (pstrb_s[3]),
        .PRDATA_S3  (prdata_s[3]),
        .PREADY_S3  (pready_s[3]),
        .PSLVERR_S3 (pslverr_s[3])
    );

    //====================================================================
    // APB Slave Instances
    //====================================================================

    afe_bridge u_bms (
        .clk      (clk),
        .rst_n    (resetn),
        .psel     (psel_s[0]),
        .penable  (penable_s[0]),
        .pwrite   (pwrite_s[0]),
        .paddr    (paddr_s[0][11:0]),
        .pwdata   (pwdata_s[0]),
        .prdata   (prdata_s[0]),
        .pready   (pready_s[0]),
        .pslverr  (pslverr_s[0]),
        .sclk     (afe_sclk),
        .mosi     (afe_mosi),
        .miso     (afe_miso),
        .cs_n     (afe_cs_n)
    );

    // I2C wires are already inout ports — no local declaration needed

    security_engine u_security (
        .clk      (clk),
        .rst_n    (resetn),
        .psel     (psel_s[1]),
        .penable  (penable_s[1]),
        .pwrite   (pwrite_s[1]),
        .paddr    (paddr_s[1][11:0]),
        .pwdata   (pwdata_s[1]),
        .prdata   (prdata_s[1]),
        .pready   (pready_s[1]),
        .pslverr  (pslverr_s[1]),
        .scl      (se_scl),
        .sda      (se_sda)
    );

    // NFC wires are already ports — no local declaration needed

    nfc_mailbox u_nfc (
        .clk             (clk),
        .rst_n           (resetn),
        .psel            (psel_s[2]),
        .penable         (penable_s[2]),
        .pwrite          (pwrite_s[2]),
        .paddr           (paddr_s[2][11:0]),
        .pwdata          (pwdata_s[2]),
        .prdata          (prdata_s[2]),
        .pready          (pready_s[2]),
        .pslverr         (pslverr_s[2]),
        .nfc_tx_req_out  (nfc_tx_req),
        .nfc_tx_data_out (nfc_tx_data),
        .nfc_tx_valid    (nfc_tx_valid),
        .nfc_rx_data_in  (nfc_rx_data),
        .nfc_rx_valid    (nfc_rx_valid),
        .nfc_done_in     (nfc_done),
        .nfc_error_in    (nfc_error)
    );

    mac_unit u_mac (
        .clk      (clk),
        .rst_n    (resetn),
        .psel     (psel_s[3]),
        .penable  (penable_s[3]),
        .pwrite   (pwrite_s[3]),
        .paddr    (paddr_s[3][11:0]),
        .pwdata   (pwdata_s[3]),
        .prdata   (prdata_s[3]),
        .pready   (pready_s[3]),
        .pslverr  (pslverr_s[3])
    );

endmodule

`default_nettype wire
