//============================================================================
// Smart BMS IC — APB Slave Stub (Placeholder)
//
// Description: Generic APB3 slave stub with 16 x 32-bit registers.
//              Used as placeholder during integration until real slave
//              modules are implemented.
//
//              Supports:
//              - 32-bit read/write with byte strobes
//              - Immediate PREADY (no wait states)
//              - PSLVERR = 0 (no errors)
//
// Parameters:
//   SLAVE_ID  — Unique ID returned in register 0 for identification
//   NUM_REGS  — Number of 32-bit registers (default 16)
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module apb_slave_stub #(
    parameter [31:0] SLAVE_ID = 32'h0000_0000,
    parameter        NUM_REGS = 16
) (
    // ── Clock / Reset ─────────────────────────────────────────────────
    input  wire        PCLK,
    input  wire        PRESETn,

    // ── APB Slave Interface ───────────────────────────────────────────
    input  wire [31:0] PADDR,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [31:0] PWDATA,
    input  wire [ 3:0] PSTRB,
    output reg  [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR
);

    //====================================================================
    // Register File
    //====================================================================
    reg [31:0] regs [0:NUM_REGS-1];

    // Register index from address (word-aligned, bits [5:2])
    wire [3:0] reg_idx = PADDR[5:2];

    // APB3: always ready, no errors
    assign PREADY  = 1'b1;
    assign PSLVERR = 1'b0;

    //====================================================================
    // Reset — Initialize registers
    //====================================================================
    integer i;
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            for (i = 0; i < NUM_REGS; i = i + 1) begin
                regs[i] <= 32'h0;
            end
            // Register 0 = Slave ID (read-only identification)
            regs[0] <= SLAVE_ID;
        end else begin
            //============================================================
            // APB Write — ACCESS phase (PSEL=1, PENABLE=1, PWRITE=1)
            //============================================================
            if (PSEL && PENABLE && PWRITE) begin
                // Byte strobe support
                if (reg_idx != 4'h0) begin   // Reg 0 is read-only (SLAVE_ID)
                    if (PSTRB[0]) regs[reg_idx][ 7: 0] <= PWDATA[ 7: 0];
                    if (PSTRB[1]) regs[reg_idx][15: 8] <= PWDATA[15: 8];
                    if (PSTRB[2]) regs[reg_idx][23:16] <= PWDATA[23:16];
                    if (PSTRB[3]) regs[reg_idx][31:24] <= PWDATA[31:24];
                end
            end
        end
    end

    //====================================================================
    // APB Read — Combinational (available in SETUP phase)
    //====================================================================
    always @(*) begin
        if (PSEL && !PWRITE) begin
            PRDATA = regs[reg_idx];
        end else begin
            PRDATA = 32'h0;
        end
    end

endmodule

`default_nettype wire
