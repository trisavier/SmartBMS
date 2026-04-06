//============================================================================
// MAC Unit Testbench
//
// 4 Test Cases:
//   1. Single multiply:      5 × 3 = 15
//   2. Accumulated SOH:      256×0x0ABC + 128×0x1234 + 64×0x0DAC
//   3. Accumulator clear:    verify ACCUM & RESULT go to 0
//   4. Overflow detection:   0x7FFF × 0x7FFF repeated → overflow
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_mac_unit;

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

    // DUT
    mac_unit u_dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .psel    (psel),
        .penable (penable),
        .pwrite  (pwrite),
        .paddr   (paddr),
        .pwdata  (pwdata),
        .prdata  (prdata),
        .pready  (pready),
        .pslverr (pslverr)
    );

    // 50 MHz clock
    always #10 clk = ~clk;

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
            psel = 0; penable = 0;
        end
    endtask

    // Trigger one MAC, wait for done
    task mac_start_and_wait;
        begin
            apb_write(12'h000, 32'h0000_0001); // CTRL.start=1
            // Poll STATUS.done
            repeat(10) begin
                apb_read(12'h014); // STATUS
                if (read_val[0]) disable mac_start_and_wait;
            end
            $display("  [WARN] MAC did not complete in time");
        end
    endtask

    //====================================================================
    // Main Test Sequence
    //====================================================================
    integer errors = 0;
    // Expected values computed in advance:
    // Test2: 256*2748 + 128*4660 + 64*3500
    //      = 703488   + 596480   + 224000   = 1523968  (0x0017_4200)
    // Wait, let me compute carefully:
    //   0x0ABC = 2748 decimal
    //   256 * 2748 = 703488
    //   0x1234 = 4660 decimal
    //   128 * 4660 = 596480
    //   0x0DAC = 3500 decimal
    //   64 * 3500 = 224000
    //   Total = 703488 + 596480 + 224000 = 1523968

    localparam [31:0] EXPECTED_SOH = 32'd1523968;

    initial begin
        $dumpfile("sim/waves/tb_mac_unit.vcd");
        $dumpvars(0, tb_mac_unit);

        clk     = 0;
        rst_n   = 0;
        psel    = 0;
        penable = 0;
        pwrite  = 0;
        paddr   = 0;
        pwdata  = 0;

        #50 rst_n = 1;
        #100;

        $display("");
        $display("================================================================");
        $display("  AI/MAC Unit — Testbench");
        $display("================================================================");
        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 1: Single multiply — 5 × 3 = 15
        //────────────────────────────────────────────────────────────────
        $display("[TEST 1] Single multiply: 5 x 3 = 15");

        // Clear accumulator first
        apb_write(12'h000, 32'h0000_0002); // CTRL.acc_clear
        repeat(2) @(posedge clk);

        apb_write(12'h004, 32'h0000_0005); // OP_A = 5
        apb_write(12'h008, 32'h0000_0003); // OP_B = 3
        mac_start_and_wait();

        apb_read(12'h010); // RESULT
        $display("  RESULT = %0d (signed: %0d)", read_val, $signed(read_val));
        if ($signed(read_val) !== 32'sd15) begin
            $display("  [FAIL] Expected 15, got %0d", $signed(read_val));
            errors = errors + 1;
        end else begin
            $display("  [PASS]");
        end

        apb_read(12'h00C); // ACCUM
        $display("  ACCUM  = %0d", $signed(read_val));
        if ($signed(read_val) !== 32'sd15) begin
            $display("  [FAIL] ACCUM expected 15");
            errors = errors + 1;
        end else begin
            $display("  [PASS]");
        end
        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 2: Accumulated SOH calculation
        //   Step 1: w1=256, V=0x0ABC (2748)   → 703488
        //   Step 2: w2=128, I=0x1234 (4660)   → 703488+596480=1299968
        //   Step 3: w3=64,  T=0x0DAC (3500)   → 1299968+224000=1523968
        //────────────────────────────────────────────────────────────────
        $display("[TEST 2] SOH weighted sum: 256*V + 128*I + 64*T");

        // Clear accumulator
        apb_write(12'h000, 32'h0000_0002);
        repeat(2) @(posedge clk);

        // Step 1: w1=256 (0x0100), V=0x0ABC
        apb_write(12'h004, 32'h0000_0100); // OP_A = 256
        apb_write(12'h008, 32'h0000_0ABC); // OP_B = 0x0ABC
        mac_start_and_wait();
        apb_read(12'h010);
        $display("  Step 1: 256 * 0x0ABC = RESULT=%0d (expect 703488)", $signed(read_val));
        if ($signed(read_val) !== 32'sd703488) begin
            $display("  [FAIL]"); errors = errors + 1;
        end

        // Step 2: w2=128 (0x0080), I=0x1234
        apb_write(12'h004, 32'h0000_0080); // OP_A = 128
        apb_write(12'h008, 32'h0000_1234); // OP_B = 0x1234
        mac_start_and_wait();
        apb_read(12'h010);
        $display("  Step 2: +128 * 0x1234 = RESULT=%0d (expect 1299968)", $signed(read_val));
        if ($signed(read_val) !== 32'sd1299968) begin
            $display("  [FAIL]"); errors = errors + 1;
        end

        // Step 3: w3=64 (0x0040), T=0x0DAC
        apb_write(12'h004, 32'h0000_0040); // OP_A = 64
        apb_write(12'h008, 32'h0000_0DAC); // OP_B = 0x0DAC
        mac_start_and_wait();
        apb_read(12'h010);
        $display("  Step 3: +64 * 0x0DAC  = RESULT=%0d (expect %0d)", $signed(read_val), EXPECTED_SOH);
        if (read_val !== EXPECTED_SOH) begin
            $display("  [FAIL]"); errors = errors + 1;
        end else begin
            $display("  [PASS] SOH score = %0d", $signed(read_val));
        end
        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 3: Accumulator Clear
        //────────────────────────────────────────────────────────────────
        $display("[TEST 3] Accumulator clear");

        apb_write(12'h000, 32'h0000_0002); // CTRL.acc_clear
        repeat(2) @(posedge clk);

        apb_read(12'h00C); // ACCUM
        $display("  ACCUM after clear = %0d", $signed(read_val));
        if (read_val !== 32'd0) begin
            $display("  [FAIL] ACCUM not zero"); errors = errors + 1;
        end else begin
            $display("  [PASS]");
        end

        apb_read(12'h010); // RESULT
        $display("  RESULT after clear = %0d", $signed(read_val));
        if (read_val !== 32'd0) begin
            $display("  [FAIL] RESULT not zero"); errors = errors + 1;
        end else begin
            $display("  [PASS]");
        end

        // Verify overflow cleared too
        apb_read(12'h014);
        if (read_val[1] !== 1'b0) begin
            $display("  [FAIL] overflow not cleared"); errors = errors + 1;
        end
        $display("");

        //────────────────────────────────────────────────────────────────
        // TEST 4: Overflow Detection
        //   0x7FFF × 0x7FFF = 0x3FFF0001 (fits 32-bit, no overflow yet)
        //   Accumulate again: 0x3FFF0001 + 0x3FFF0001 = 0x7FFE0002
        //   (still fits)
        //   Accumulate again: 0x7FFE0002 + 0x3FFF0001 → overflow!
        //────────────────────────────────────────────────────────────────
        $display("[TEST 4] Overflow detection");

        apb_write(12'h000, 32'h0000_0002); // Clear
        repeat(2) @(posedge clk);

        apb_write(12'h004, 32'h0000_7FFF); // OP_A = 32767
        apb_write(12'h008, 32'h0000_7FFF); // OP_B = 32767

        // Round 1: 0 + 32767*32767 = 1073676289 (0x3FFF0001) — no overflow
        mac_start_and_wait();
        apb_read(12'h014); // STATUS
        $display("  Round 1: overflow=%b", read_val[1]);

        // Round 2: 0x3FFF0001 + 0x3FFF0001 = 0x7FFE0002 — no overflow yet
        mac_start_and_wait();
        apb_read(12'h014);
        $display("  Round 2: overflow=%b", read_val[1]);

        // Round 3: 0x7FFE0002 + 0x3FFF0001 = 0xBFFD0003 — OVERFLOW!
        mac_start_and_wait();
        apb_read(12'h014);
        $display("  Round 3: overflow=%b (expect 1)", read_val[1]);
        if (read_val[1] !== 1'b1) begin
            $display("  [FAIL] overflow not detected!"); errors = errors + 1;
        end else begin
            $display("  [PASS] Overflow correctly detected");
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
        #1_000_000;
        $display("[TIMEOUT] Simulation exceeded limit");
        $finish;
    end

endmodule
`default_nettype wire
