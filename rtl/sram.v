//============================================================================
// SRAM Module (64KB)
// 
// Tách ra thành module riêng biệt nhằm mục đích blackbox (chuẩn công nghiệp)
// không cho Yosys tổng hợp nó thành hàng triệu Flip-flops.
// Module này sẽ tự động parse file firmware.hex để nạp chương trình vào mảng.
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module sram #(
    parameter SRAM_WORDS = 16384  // 64KB
) (
    input  wire        clk,
    input  wire        is_sram_access,
    input  wire [31:0] mem_addr,
    input  wire [31:0] mem_wdata,
    input  wire [ 3:0] mem_wstrb,
    output reg         sram_ready,
    output reg  [31:0] sram_rdata
);

`ifdef SIMULATION
    reg [31:0] mem [0:SRAM_WORDS-1];

    // Initialize SRAM from hex file (for testbench firmware loading)
    initial begin
        $readmemh("firmware.hex", mem);
    end

    // SRAM read/write — single-cycle access
    always @(posedge clk) begin
        sram_ready <= 1'b0;
        if (is_sram_access && !sram_ready) begin
            sram_ready <= 1'b1;
            sram_rdata <= mem[mem_addr[15:2]];
            if (mem_wstrb[0]) mem[mem_addr[15:2]][ 7: 0] <= mem_wdata[ 7: 0];
            if (mem_wstrb[1]) mem[mem_addr[15:2]][15: 8] <= mem_wdata[15: 8];
            if (mem_wstrb[2]) mem[mem_addr[15:2]][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) mem[mem_addr[15:2]][31:24] <= mem_wdata[31:24];
        end
    end
`else
    // Synthesis Stub for Physical Design
    // OpenLane will just tie off these signals, preventing an explosion of FFs
    always @(posedge clk) begin
        sram_ready <= is_sram_access;
        sram_rdata <= 32'h0;
    end
`endif

endmodule
`default_nettype wire
