//============================================================================
// NFC Mailbox Testbench
//
// Description: Verifies nfc_mailbox module with 3 test cases:
//   1. TX path: RISC-V writes 8 bytes, triggers TX, NFC ctrl reads them
//   2. RX path: NFC ctrl streams 6 bytes in, RISC-V reads mailbox
//   3. Error:   TX triggered but NFC ctrl asserts error
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_nfc_mailbox;

    reg clk;
    reg rst_n;

    // APB
    reg         psel;
    reg         penable;
    reg         pwrite;
    reg  [11:0] paddr;
    reg  [31:0] pwdata;
    wire [31:0] prdata;
    wire        pready;
    wire        pslverr;

    // NFC controller interface
    wire        nfc_tx_req_out;
    wire [7:0]  nfc_tx_data_out;
    wire        nfc_tx_valid;
    reg  [7:0]  nfc_rx_data_in;
    reg         nfc_rx_valid;
    reg         nfc_done_in;
    reg         nfc_error_in;

    // DUT
    nfc_mailbox u_dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .psel            (psel),
        .penable         (penable),
        .pwrite          (pwrite),
        .paddr           (paddr),
        .pwdata          (pwdata),
        .prdata          (prdata),
        .pready          (pready),
        .pslverr         (pslverr),
        .nfc_tx_req_out  (nfc_tx_req_out),
        .nfc_tx_data_out (nfc_tx_data_out),
        .nfc_tx_valid    (nfc_tx_valid),
        .nfc_rx_data_in  (nfc_rx_data_in),
        .nfc_rx_valid    (nfc_rx_valid),
        .nfc_done_in     (nfc_done_in),
        .nfc_error_in    (nfc_error_in)
    );

    // 50 MHz clock
    always #10 clk = ~clk;

    //====================================================================
    // NFC Controller Emulator — TX side
    //====================================================================
    // Captures bytes streamed out by the DUT
    reg [7:0] captured_tx [0:255];
    integer   captured_cnt = 0;

    always @(posedge clk) begin
        if (nfc_tx_valid) begin
            captured_tx[captured_cnt] = nfc_tx_data_out;
            $display("  [NFC-TX] Byte %0d: 0x%02X", captured_cnt, nfc_tx_data_out);
            captured_cnt = captured_cnt + 1;
        end
    end

    //====================================================================
    // APB Tasks
    //====================================================================
    task apb_write;
        input [11:0] addr;
        input [31:0] data;
        begin
            @(posedge clk);
            paddr = addr; psel = 1; penable = 0; pwrite = 1; pwdata = data;
            @(posedge clk);
            penable = 1;
            @(posedge clk); // Hold for sequential write to capture
            @(posedge clk);
            psel = 0; penable = 0; pwrite = 0;
        end
    endtask

    reg [31:0] read_val;
    task apb_read;
        input [11:0] addr;
        begin
            @(posedge clk);
            paddr = addr; psel = 1; penable = 0; pwrite = 0;
            @(posedge clk);
            penable = 1;
            @(posedge clk);
            read_val = prdata;
            @(posedge clk);
            psel = 0; penable = 0;
        end
    endtask

    // Poll until STATUS bit is set or timeout
    task poll_status;
        input [0:0] bit_pos; // 0=tx_done, 1=rx_new_data, 2=nfc_error
        input integer max_cycles;
        output ok;
        integer cnt;
        begin
            ok = 0;
            for (cnt = 0; cnt < max_cycles; cnt = cnt + 1) begin
                apb_read(12'h004); // STATUS
                if (read_val[bit_pos]) begin
                    ok = 1;
                    cnt = max_cycles; // break
                end
            end
        end
    endtask

    //====================================================================
    // Main Test Sequence
    //====================================================================
    integer errors = 0;
    reg poll_ok;

    initial begin
        $dumpfile("sim/waves/tb_nfc_mailbox.vcd");
        $dumpvars(0, tb_nfc_mailbox);

        clk          = 0;
        rst_n        = 0;
        psel         = 0;
        penable      = 0;
        pwrite       = 0;
        paddr        = 0;
        pwdata       = 0;
        nfc_rx_data_in = 0;
        nfc_rx_valid = 0;
        nfc_done_in  = 0;
        nfc_error_in = 0;

        #50 rst_n = 1;
        #100;

        $display("");
        $display("================================================================");
        $display("  NFC Mailbox — Testbench");
        $display("================================================================");
        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 1: TX Path
        //────────────────────────────────────────────────────────────────
        $display("[TEST 1] TX Path: Write 8 bytes, trigger TX, verify stream");

        // Write 8 bytes into MAILBOX (2 words at 0x10 and 0x14)
        // Word 0: 0x10 → bytes: 0xAA, 0xBB, 0xCC, 0xDD
        // Word 1: 0x14 → bytes: 0x11, 0x22, 0x33, 0x44
        apb_write(12'h010, 32'hDDCCBBAA);
        apb_write(12'h014, 32'h44332211);

        // Set LEN = 8
        apb_write(12'h008, 32'h0000_0008);

        // Trigger TX: CTRL.tx_req = 1
        captured_cnt = 0;
        apb_write(12'h000, 32'h0000_0001);

        // Check busy is set
        repeat(2) @(posedge clk);
        apb_read(12'h000); // CTRL
        if (read_val[2] != 1'b1) begin
            $display("  [WARN] busy not set");
        end else begin
            $display("  busy=1 during TX — OK");
        end

        // Wait for all bytes to be streamed, then assert nfc_done
        repeat(20) @(posedge clk);
        nfc_done_in = 1;
        @(posedge clk);
        nfc_done_in = 0;

        // Poll STATUS.tx_done
        poll_status(0, 100, poll_ok);
        if (!poll_ok) begin
            $display("  [FAIL] tx_done never set!");
            errors = errors + 1;
        end else begin
            $display("  tx_done=1 — OK");
        end

        // Verify captured bytes
        if (captured_cnt != 8) begin
            $display("  [FAIL] Expected 8 TX bytes, got %0d", captured_cnt);
            errors = errors + 1;
        end else begin
            $display("  TX streamed %0d bytes — OK", captured_cnt);
        end

        // Verify byte order: AA BB CC DD 11 22 33 44
        if (captured_tx[0] !== 8'hAA) begin $display("  [FAIL] byte0=0x%02X exp 0xAA", captured_tx[0]); errors=errors+1; end
        if (captured_tx[1] !== 8'hBB) begin $display("  [FAIL] byte1=0x%02X exp 0xBB", captured_tx[1]); errors=errors+1; end
        if (captured_tx[4] !== 8'h11) begin $display("  [FAIL] byte4=0x%02X exp 0x11", captured_tx[4]); errors=errors+1; end
        if (captured_tx[7] !== 8'h44) begin $display("  [FAIL] byte7=0x%02X exp 0x44", captured_tx[7]); errors=errors+1; end

        // Verify busy cleared
        apb_read(12'h000);
        if (read_val[2] != 1'b0) begin
            $display("  [FAIL] busy not cleared after TX");
            errors = errors + 1;
        end else begin
            $display("  busy=0 after TX — OK");
        end
        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 2: RX Path
        //────────────────────────────────────────────────────────────────
        $display("[TEST 2] RX Path: NFC ctrl streams 6 bytes, RISC-V reads");

        // Set rx_ready
        apb_write(12'h000, 32'h0000_0002); // CTRL.rx_ready=1

        // Stream 6 bytes in from NFC controller
        // Drive data at negedge to avoid race with DUT posedge sampling
        @(negedge clk);
        nfc_rx_data_in = 8'hF0; nfc_rx_valid = 1;
        @(posedge clk); $display("  [NFC-RX] Byte 0: 0xF0");
        @(negedge clk); nfc_rx_data_in = 8'hE1;
        @(posedge clk); $display("  [NFC-RX] Byte 1: 0xE1");
        @(negedge clk); nfc_rx_data_in = 8'hD2;
        @(posedge clk); $display("  [NFC-RX] Byte 2: 0xD2");
        @(negedge clk); nfc_rx_data_in = 8'hC3;
        @(posedge clk); $display("  [NFC-RX] Byte 3: 0xC3");
        @(negedge clk); nfc_rx_data_in = 8'hB4;
        @(posedge clk); $display("  [NFC-RX] Byte 4: 0xB4");
        @(negedge clk); nfc_rx_data_in = 8'hA5;
        @(posedge clk); $display("  [NFC-RX] Byte 5: 0xA5");
        @(negedge clk); nfc_rx_valid = 0; // Stop RX burst
        @(posedge clk);

        // Wait a few cycles for RX FSM to reach COMPLETE
        repeat(5) @(posedge clk);

        // Poll STATUS.rx_new_data
        poll_status(1, 100, poll_ok);
        if (!poll_ok) begin
            $display("  [FAIL] rx_new_data never set!");
            errors = errors + 1;
        end else begin
            $display("  rx_new_data=1 — OK");
        end

        // Read mailbox and verify data
        // 6 bytes: F0 E1 D2 C3 B4 A5 → Word0=0xC3D2E1F0, Word1=0x????A5B4
        apb_read(12'h010); // MAILBOX[0]
        $display("  MAILBOX[0] = 0x%08X", read_val);
        if (read_val[7:0]   !== 8'hF0) begin $display("  [FAIL] mbox byte0"); errors=errors+1; end
        if (read_val[15:8]  !== 8'hE1) begin $display("  [FAIL] mbox byte1"); errors=errors+1; end
        if (read_val[23:16] !== 8'hD2) begin $display("  [FAIL] mbox byte2"); errors=errors+1; end
        if (read_val[31:24] !== 8'hC3) begin $display("  [FAIL] mbox byte3"); errors=errors+1; end

        apb_read(12'h014); // MAILBOX[1]
        $display("  MAILBOX[1] = 0x%08X", read_val);
        if (read_val[7:0]  !== 8'hB4) begin $display("  [FAIL] mbox byte4"); errors=errors+1; end
        if (read_val[15:8] !== 8'hA5) begin $display("  [FAIL] mbox byte5"); errors=errors+1; end

        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 3: Error Handling
        //────────────────────────────────────────────────────────────────
        $display("[TEST 3] Error: TX + nfc_error_in asserted");

        // Write some data and trigger TX
        apb_write(12'h010, 32'hDEADBEEF);
        apb_write(12'h008, 32'h0000_0004);  // LEN=4
        apb_write(12'h000, 32'h0000_0001);  // CTRL.tx_req=1

        // Wait a few cycles then assert error
        repeat(5) @(posedge clk);
        nfc_error_in = 1;
        @(posedge clk);
        nfc_error_in = 0;

        // Wait for FSM to settle
        repeat(5) @(posedge clk);

        // Check STATUS.nfc_error
        apb_read(12'h004);
        $display("  STATUS = 0x%08X", read_val);
        if (read_val[2] !== 1'b1) begin
            $display("  [FAIL] nfc_error not set!");
            errors = errors + 1;
        end else begin
            $display("  nfc_error=1 — OK");
        end

        // Check busy cleared
        apb_read(12'h000);
        if (read_val[2] !== 1'b0) begin
            $display("  [FAIL] busy not cleared after error!");
            errors = errors + 1;
        end else begin
            $display("  busy=0 after error — OK");
        end
        $display("");

        //────────────────────────────────────────────────────────────────
        // Summary
        //────────────────────────────────────────────────────────────────
        $display("================================================================");
        if (errors == 0) begin
            $display("  RESULT: ALL TESTS PASSED  (%0d errors)", errors);
        end else begin
            $display("  RESULT: FAILED  (%0d errors)", errors);
        end
        $display("================================================================");
        $display("");

        #200;
        $finish;
    end

    // Timeout watchdog
    initial begin
        #5_000_000;
        $display("[TIMEOUT] Simulation exceeded limit — aborting");
        $finish;
    end

endmodule
`default_nettype wire
