//============================================================================
// Smart BMS IC — APB Interconnect (1 Master, 4 Slaves)
//
// Description: APB3-compliant bus decoder/mux. Decodes master address to
//              select one of 4 slave peripherals. Implements the full
//              APB3 SETUP → ACCESS handshake with PREADY/PSLVERR support.
//
// Slaves:
//   0 — BMS Frontend    (0x4000_1000)
//   1 — Security Engine (0x4000_2000)
//   2 — NFC Interface   (0x4000_3000)
//   3 — AI/MAC Unit     (0x4000_4000)
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

`include "apb_pkg.vh"

module apb_interconnect (
    // ── Clock / Reset ─────────────────────────────────────────────────
    input  wire        PCLK,
    input  wire        PRESETn,

    // ── APB Master Interface (from bridge) ────────────────────────────
    input  wire [31:0] PADDR,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [31:0] PWDATA,
    input  wire [ 3:0] PSTRB,
    output reg  [31:0] PRDATA,
    output reg         PREADY,
    output reg         PSLVERR,

    // ── Slave 0: BMS Frontend ─────────────────────────────────────────
    output wire [31:0] PADDR_S0,
    output wire        PSEL_S0,
    output wire        PENABLE_S0,
    output wire        PWRITE_S0,
    output wire [31:0] PWDATA_S0,
    output wire [ 3:0] PSTRB_S0,
    input  wire [31:0] PRDATA_S0,
    input  wire        PREADY_S0,
    input  wire        PSLVERR_S0,

    // ── Slave 1: Security Engine ──────────────────────────────────────
    output wire [31:0] PADDR_S1,
    output wire        PSEL_S1,
    output wire        PENABLE_S1,
    output wire        PWRITE_S1,
    output wire [31:0] PWDATA_S1,
    output wire [ 3:0] PSTRB_S1,
    input  wire [31:0] PRDATA_S1,
    input  wire        PREADY_S1,
    input  wire        PSLVERR_S1,

    // ── Slave 2: NFC Interface ────────────────────────────────────────
    output wire [31:0] PADDR_S2,
    output wire        PSEL_S2,
    output wire        PENABLE_S2,
    output wire        PWRITE_S2,
    output wire [31:0] PWDATA_S2,
    output wire [ 3:0] PSTRB_S2,
    input  wire [31:0] PRDATA_S2,
    input  wire        PREADY_S2,
    input  wire        PSLVERR_S2,

    // ── Slave 3: AI/MAC Unit ──────────────────────────────────────────
    output wire [31:0] PADDR_S3,
    output wire        PSEL_S3,
    output wire        PENABLE_S3,
    output wire        PWRITE_S3,
    output wire [31:0] PWDATA_S3,
    output wire [ 3:0] PSTRB_S3,
    input  wire [31:0] PRDATA_S3,
    input  wire        PREADY_S3,
    input  wire        PSLVERR_S3
);

    //====================================================================
    // Address Decode — slave select from PADDR[15:12]
    //====================================================================
    reg [3:0] slave_sel;

    always @(*) begin
        slave_sel = 4'b0000;
        if (PSEL) begin
            case (PADDR[`SLV_SEL_BITS])
                `SLV0_BMS_SEL      : slave_sel = 4'b0001;
                `SLV1_SECURITY_SEL : slave_sel = 4'b0010;
                `SLV2_NFC_SEL      : slave_sel = 4'b0100;
                `SLV3_AIMAC_SEL    : slave_sel = 4'b1000;
                default            : slave_sel = 4'b0000;
            endcase
        end
    end

    //====================================================================
    // Fan-out: Common signals broadcast to all slaves
    // PSEL per-slave is gated by address decode
    //====================================================================
    // Address (pass through lower 12 bits as slave-local offset)
    assign PADDR_S0  = {20'b0, PADDR[11:0]};
    assign PADDR_S1  = {20'b0, PADDR[11:0]};
    assign PADDR_S2  = {20'b0, PADDR[11:0]};
    assign PADDR_S3  = {20'b0, PADDR[11:0]};

    // PSEL — only the selected slave gets PSEL=1
    assign PSEL_S0   = slave_sel[0];
    assign PSEL_S1   = slave_sel[1];
    assign PSEL_S2   = slave_sel[2];
    assign PSEL_S3   = slave_sel[3];

    // PENABLE — broadcast (only selected slave has PSEL anyway)
    assign PENABLE_S0 = PENABLE;
    assign PENABLE_S1 = PENABLE;
    assign PENABLE_S2 = PENABLE;
    assign PENABLE_S3 = PENABLE;

    // PWRITE — broadcast
    assign PWRITE_S0 = PWRITE;
    assign PWRITE_S1 = PWRITE;
    assign PWRITE_S2 = PWRITE;
    assign PWRITE_S3 = PWRITE;

    // PWDATA — broadcast
    assign PWDATA_S0 = PWDATA;
    assign PWDATA_S1 = PWDATA;
    assign PWDATA_S2 = PWDATA;
    assign PWDATA_S3 = PWDATA;

    // PSTRB — broadcast
    assign PSTRB_S0  = PSTRB;
    assign PSTRB_S1  = PSTRB;
    assign PSTRB_S2  = PSTRB;
    assign PSTRB_S3  = PSTRB;

    //====================================================================
    // Mux-back: Read data, ready, and error from selected slave
    //====================================================================
    always @(*) begin
        case (slave_sel)
            4'b0001: begin
                PRDATA  = PRDATA_S0;
                PREADY  = PREADY_S0;
                PSLVERR = PSLVERR_S0;
            end
            4'b0010: begin
                PRDATA  = PRDATA_S1;
                PREADY  = PREADY_S1;
                PSLVERR = PSLVERR_S1;
            end
            4'b0100: begin
                PRDATA  = PRDATA_S2;
                PREADY  = PREADY_S2;
                PSLVERR = PSLVERR_S2;
            end
            4'b1000: begin
                PRDATA  = PRDATA_S3;
                PREADY  = PREADY_S3;
                PSLVERR = PSLVERR_S3;
            end
            default: begin
                PRDATA  = 32'hDEAD_BEEF;   // Bus error: unmapped address
                PREADY  = 1'b1;            // Complete immediately
                PSLVERR = 1'b1;            // Signal slave error
            end
        endcase
    end

endmodule

`default_nettype wire
