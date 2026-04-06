//============================================================================
// Smart BMS IC — APB Package (Constants & Address Map)
//
// Description: Shared defines for APB bus address decoding and system config
// Author:      RTL Engineer
// Date:        2026-04-06
//============================================================================

`ifndef APB_PKG_VH
`define APB_PKG_VH

// ── System Configuration ──────────────────────────────────────────────────
`define SYS_CLK_FREQ    50_000_000      // 50 MHz system clock
`define NUM_APB_SLAVES  4

// ── Memory Map ────────────────────────────────────────────────────────────
// SRAM region: 0x0000_0000 — 0x0000_FFFF (64KB)
`define SRAM_BASE_ADDR  32'h0000_0000
`define SRAM_SIZE       32'h0001_0000   // 64KB

// APB peripheral region: 0x4000_0000 — 0x4000_FFFF
`define APB_BASE_ADDR   32'h4000_0000
`define APB_ADDR_MASK   32'hFFFF_0000   // Top 16 bits for region decode

// ── APB Slave Addresses ──────────────────────────────────────────────────
// Each slave has 4KB address space (12-bit offset = 0x000 — 0xFFF)
`define SLV0_BMS_BASE       32'h4000_1000
`define SLV1_SECURITY_BASE  32'h4000_2000
`define SLV2_NFC_BASE       32'h4000_3000
`define SLV3_AIMAC_BASE     32'h4000_4000

// Slave select decode bits [15:12] within APB region
`define SLV_SEL_BITS    15:12
`define SLV0_BMS_SEL        4'h1
`define SLV1_SECURITY_SEL   4'h2
`define SLV2_NFC_SEL        4'h3
`define SLV3_AIMAC_SEL      4'h4

// ── APB Transfer Constants ───────────────────────────────────────────────
`define APB_DATA_WIDTH  32
`define APB_ADDR_WIDTH  32

// APB PROT encoding (not used in APB3, reserved for future)
`define APB_PROT_NORMAL     3'b000
`define APB_PROT_PRIVILEGED 3'b001

// ── PicoRV32 Configuration ──────────────────────────────────────────────
`define PICORV32_ENABLE_MUL      1      // RV32IM: M extension enabled
`define PICORV32_ENABLE_DIV      1      // RV32IM: Division enabled
`define PICORV32_COMPRESSED_ISA  0      // No compressed (C) extension
`define PICORV32_ENABLE_IRQ      1      // IRQ support enabled
`define PICORV32_BARREL_SHIFTER  1      // Fast barrel shifter
`define PICORV32_STACKADDR       32'h0000_FFFC   // Top of SRAM

`endif // APB_PKG_VH
