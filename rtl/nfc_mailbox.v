//============================================================================
// NFC Mailbox — APB Slave + Shared Mailbox Buffer + TX/RX Control
//
// Mô tả: Module này đóng vai trò cầu nối giữa RISC-V CPU và NFC
//         controller bên ngoài (VD: ST25R3916).
//
// Tại sao dùng Mailbox thay vì DMA trực tiếp?
//   - NFC payload nhỏ (max 240 bytes), không cần bandwidth cao
//   - Mailbox đơn giản hóa handshaking: CPU ghi xong → set tx_req
//   - Tránh complexity của DMA arbiter trong chip nhỏ
//
// Cách APB và NFC controller chia sẻ cùng mailbox_mem:
//   - APB (RISC-V) truy cập qua PADDR khi PSEL=1
//   - NFC controller truy cập qua nfc_tx_data_out / nfc_rx_data_in
//   - Conflict resolution: TX path chỉ đọc mailbox (NFC ctrl side),
//     RX path chỉ ghi mailbox (NFC ctrl side), APB có quyền R/W bất kỳ lúc nào
//   - busy flag ngăn RISC-V trigger mới khi đang TX/RX
//
// Register Map (offset from 0x4000_3000):
//   0x00 — CTRL:     [0]=tx_req, [1]=rx_ready, [2]=busy (RO)
//   0x04 — STATUS:   [0]=tx_done, [1]=rx_new_data, [2]=nfc_error
//   0x08 — LEN:      [7:0]=tx_len (max 240)
//   0x0C — reserved
//   0x10..0xFF — MAILBOX_DATA: 240 bytes / 60 words
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module nfc_mailbox (
    // ── Clock / Reset ─────────────────────────────────────────────────
    input  wire        clk,
    input  wire        rst_n,

    // ── APB Slave Interface ───────────────────────────────────────────
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [11:0] paddr,
    input  wire [31:0] pwdata,
    output reg  [31:0] prdata,
    output wire        pready,
    output wire        pslverr,

    // ── NFC Controller Interface ──────────────────────────────────────
    // TX path: bytes streamed out to NFC controller
    output reg         nfc_tx_req_out,   // Pulse: new TX request ready
    output reg  [7:0]  nfc_tx_data_out,  // TX byte stream
    output reg         nfc_tx_valid,     // TX byte valid strobe

    // RX path: bytes streamed in from NFC controller
    input  wire [7:0]  nfc_rx_data_in,   // RX byte from NFC controller
    input  wire        nfc_rx_valid,     // RX byte valid strobe

    // Handshake signals from NFC controller
    input  wire        nfc_done_in,      // NFC controller finished TX
    input  wire        nfc_error_in      // NFC controller reports error
);

    //====================================================================
    // APB: No wait states, no errors
    //====================================================================
    assign pready  = 1'b1;
    assign pslverr = 1'b0;

    //====================================================================
    // Register Address Decode
    //====================================================================
    // 0x00=CTRL (addr[7:2]=0), 0x04=STATUS (1), 0x08=LEN (2), 0x0C=rsvd (3)
    // 0x10..0xFF = MAILBOX (word index 4..63, but we use 4..63 mapped to mem 0..59)
    wire [5:0] word_addr = paddr[7:2];  // 6-bit word index
    wire       is_ctrl   = (word_addr == 6'd0);
    wire       is_status = (word_addr == 6'd1);
    wire       is_len    = (word_addr == 6'd2);
    wire       is_mbox   = (word_addr >= 6'd4) && (word_addr <= 6'd63);
    wire [5:0] mbox_idx  = word_addr - 6'd4; // 0..59

    //====================================================================
    // Mailbox SRAM — 60 × 32-bit = 240 bytes
    //====================================================================
    reg [31:0] mailbox_mem [0:59];

    //====================================================================
    // Control / Status Registers
    //====================================================================
    reg        tx_req_r;        // Start TX trigger (self-clearing)
    reg        rx_ready_r;      // CPU signals ready to receive
    reg        busy_r;          // Busy during TX or RX operation
    reg        tx_done_r;       // TX completed successfully
    reg        rx_new_data_r;   // New RX data available
    reg        nfc_error_r;     // Error flag
    reg [7:0]  tx_len_r;        // Number of valid bytes to TX (max 240)

    //====================================================================
    // TX FSM States
    //====================================================================
    localparam TX_IDLE        = 3'd0;
    localparam TX_REQ_PULSE   = 3'd1;  // Pulse nfc_tx_req_out
    localparam TX_STREAM      = 3'd2;  // Stream bytes out
    localparam TX_WAIT_DONE   = 3'd3;  // Wait for nfc_done_in
    localparam TX_DONE        = 3'd4;  // Cleanup

    reg [2:0]  tx_state;
    reg [7:0]  tx_byte_cnt;    // Current byte being streamed
    reg [5:0]  tx_word_idx;    // Current mailbox word index
    reg [1:0]  tx_byte_sel;    // Byte lane within current word (0..3)

    //====================================================================
    // RX FSM States
    //====================================================================
    localparam RX_IDLE      = 2'd0;
    localparam RX_RECEIVING = 2'd1;
    localparam RX_COMPLETE  = 2'd2;

    reg [1:0]  rx_state;
    reg [7:0]  rx_byte_cnt;    // Number of bytes received
    reg [5:0]  rx_word_idx;    // Current mailbox word index for RX
    reg [1:0]  rx_byte_sel;    // Byte lane within current word

    //====================================================================
    // APB Write Logic
    //====================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_req_r   <= 1'b0;
            rx_ready_r <= 1'b0;
            tx_len_r   <= 8'd0;
        end else begin
            // Self-clearing pulses
            if (tx_req_r) tx_req_r <= 1'b0;

            if (psel && penable && pwrite) begin
                if (is_ctrl) begin
                    if (pwdata[0] && !busy_r) tx_req_r <= 1'b1;
                    rx_ready_r <= pwdata[1];
                end
                if (is_len) begin
                    tx_len_r <= pwdata[7:0];
                end
            end
        end
    end

    //====================================================================
    // APB Read Logic — Combinational mux
    //====================================================================
    always @(*) begin
        prdata = 32'h0;
        if (psel && !pwrite) begin
            if (is_ctrl)        prdata = {29'd0, busy_r, rx_ready_r, 1'b0};
            else if (is_status) prdata = {29'd0, nfc_error_r, rx_new_data_r, tx_done_r};
            else if (is_len)    prdata = {24'd0, tx_len_r};
            else if (is_mbox)   prdata = mailbox_mem[mbox_idx];
        end
    end

    //====================================================================
    // TX State Machine — Streams mailbox bytes to NFC controller
    //====================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_state       <= TX_IDLE;
            busy_r         <= 1'b0;
            tx_done_r      <= 1'b0;
            nfc_error_r    <= 1'b0;
            nfc_tx_req_out <= 1'b0;
            nfc_tx_data_out<= 8'h0;
            nfc_tx_valid   <= 1'b0;
            tx_byte_cnt    <= 8'h0;
            tx_word_idx    <= 6'h0;
            tx_byte_sel    <= 2'h0;
        end else begin
            // Default: clear strobes
            nfc_tx_req_out <= 1'b0;
            nfc_tx_valid   <= 1'b0;

            // Capture error from NFC controller at any time
            if (nfc_error_in && busy_r) begin
                nfc_error_r <= 1'b1;
                busy_r      <= 1'b0;
                tx_state    <= TX_IDLE;
            end else begin
                case (tx_state)
                    TX_IDLE: begin
                        if (tx_req_r && tx_len_r > 0) begin
                            busy_r      <= 1'b1;
                            tx_done_r   <= 1'b0;
                            nfc_error_r <= 1'b0;
                            tx_byte_cnt <= 8'd0;
                            tx_word_idx <= 6'd0;
                            tx_byte_sel <= 2'd0;
                            tx_state    <= TX_REQ_PULSE;
                        end
                    end

                    // Pulse the TX request signal to NFC controller
                    TX_REQ_PULSE: begin
                        nfc_tx_req_out <= 1'b1;
                        tx_state       <= TX_STREAM;
                    end

                    // Stream bytes out from mailbox, one per clock
                    TX_STREAM: begin
                        if (tx_byte_cnt < tx_len_r) begin
                            // Extract byte from mailbox word
                            case (tx_byte_sel)
                                2'd0: nfc_tx_data_out <= mailbox_mem[tx_word_idx][ 7: 0];
                                2'd1: nfc_tx_data_out <= mailbox_mem[tx_word_idx][15: 8];
                                2'd2: nfc_tx_data_out <= mailbox_mem[tx_word_idx][23:16];
                                2'd3: nfc_tx_data_out <= mailbox_mem[tx_word_idx][31:24];
                            endcase
                            nfc_tx_valid <= 1'b1;
                            tx_byte_cnt  <= tx_byte_cnt + 1'b1;

                            // Advance byte lane / word index
                            if (tx_byte_sel == 2'd3) begin
                                tx_byte_sel <= 2'd0;
                                tx_word_idx <= tx_word_idx + 1'b1;
                            end else begin
                                tx_byte_sel <= tx_byte_sel + 1'b1;
                            end
                        end else begin
                            tx_state <= TX_WAIT_DONE;
                        end
                    end

                    // Wait for NFC controller to confirm TX complete
                    TX_WAIT_DONE: begin
                        if (nfc_done_in) begin
                            tx_state <= TX_DONE;
                        end
                    end

                    // Clean up, set tx_done flag
                    TX_DONE: begin
                        tx_done_r <= 1'b1;
                        busy_r    <= 1'b0;
                        tx_state  <= TX_IDLE;
                    end

                    default: tx_state <= TX_IDLE;
                endcase
            end
        end
    end

    //====================================================================
    // RX State Machine — Receives bytes from NFC controller into mailbox
    //   Runs independently (parallel to TX FSM).
    //   busy_r is shared — RX also uses it when actively receiving.
    //====================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_state      <= RX_IDLE;
            rx_new_data_r <= 1'b0;
            rx_byte_cnt   <= 8'd0;
            rx_word_idx   <= 6'd0;
            rx_byte_sel   <= 2'd0;
        end else begin
            // Clear rx_new_data_r if firmware writes RX_READY
            if (psel && pwrite && paddr[11:0] == 12'h000 && pwdata[1]) begin
                rx_new_data_r <= 1'b0;
            end else begin
                case (rx_state)
                    RX_IDLE: begin
                    if (nfc_rx_valid && rx_ready_r) begin
                        // First byte arriving — transition to receiving
                        // byte0 is captured by the dedicated mem block below
                        rx_new_data_r <= 1'b0;
                        rx_byte_cnt   <= 8'd1;
                        rx_word_idx   <= 6'd0;
                        rx_byte_sel   <= 2'd1; // byte0 already written, next is byte1
                        rx_state      <= RX_RECEIVING;
                    end
                end

                RX_RECEIVING: begin
                    if (nfc_rx_valid) begin
                        // Byte count tracked here; mem write handled below
                        rx_byte_cnt <= rx_byte_cnt + 1'b1;

                        if (rx_byte_sel == 2'd3) begin
                            rx_byte_sel <= 2'd0;
                            rx_word_idx <= rx_word_idx + 1'b1;
                        end else begin
                            rx_byte_sel <= rx_byte_sel + 1'b1;
                        end
                    end else begin
                        // No more valid bytes — RX burst complete
                        rx_state <= RX_COMPLETE;
                    end
                end

                RX_COMPLETE: begin
                    rx_new_data_r <= 1'b1;
                    rx_state      <= RX_IDLE;
                end

                default: rx_state <= RX_IDLE;
            endcase
            end
        end
    end

    //====================================================================
    // Initialize mailbox memory (simulation only)
    //====================================================================
    integer i;
    initial begin
        for (i = 0; i < 60; i = i + 1)
            mailbox_mem[i] = 32'h0;
    end

    //====================================================================
    // Dedicated Memory Block to avoid multiple drivers
    //====================================================================
    always @(posedge clk) begin
        if (psel && penable && pwrite && is_mbox) begin
            mailbox_mem[mbox_idx] <= pwdata;
        end else if (rx_state == RX_IDLE && nfc_rx_valid && rx_ready_r) begin
            // Capture the very first byte at byte_sel=0
            mailbox_mem[0][7:0] <= nfc_rx_data_in;
        end else if (rx_state == RX_RECEIVING && nfc_rx_valid) begin
            case (rx_byte_sel)
                2'd0: mailbox_mem[rx_word_idx][ 7: 0] <= nfc_rx_data_in;
                2'd1: mailbox_mem[rx_word_idx][15: 8] <= nfc_rx_data_in;
                2'd2: mailbox_mem[rx_word_idx][23:16] <= nfc_rx_data_in;
                2'd3: mailbox_mem[rx_word_idx][31:24] <= nfc_rx_data_in;
            endcase
        end
    end

endmodule
`default_nettype wire
