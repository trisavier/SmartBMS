//============================================================================
// AFE Bridge Testbench
//
// Description: Verifies afe_bridge module interfacing with a mocked AFE slave.
//              - Uses APB to start sampling.
//              - Checks busy flag.
//              - Intercepts 3 transactions to supply 16-bit mock ADC data.
//              - Verifies final APB status and ADC values.
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_afe_bridge;

    reg clk;
    reg rst_n;
    
    // APB interface
    reg        psel;
    reg        penable;
    reg        pwrite;
    reg [11:0] paddr;
    reg [31:0] pwdata;
    wire [31:0] prdata;
    wire       pready;
    wire       pslverr;
    
    // SPI interface
    wire sclk;
    wire mosi;
    reg  miso;
    wire cs_n;

    // DUT
    afe_bridge u_dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .psel    (psel),
        .penable (penable),
        .pwrite  (pwrite),
        .paddr   (paddr),
        .pwdata  (pwdata),
        .prdata  (prdata),
        .pready  (pready),
        .pslverr (pslverr),
        .sclk    (sclk),
        .mosi    (mosi),
        .miso    (miso),
        .cs_n    (cs_n)
    );

    // Clock gen: 50MHz
    always #10 clk = ~clk;

    //====================================================================
    // SPI Slave Emulator (AFE Chip)
    // - Mode 0: Shift out on negedge, sample on posedge.
    // - Based on transaction sequence (V -> I -> T), preload data.
    //====================================================================
    reg [15:0] spi_sr;
    reg [15:0] captured_rx;
    integer trans_cnt = 0;
    reg in_trans = 0;

    always @(negedge cs_n) begin
        in_trans = 1;
        if (trans_cnt == 0) spi_sr = 16'h1234;      // Voltage
        else if (trans_cnt == 1) spi_sr = 16'h5678; // Current
        else if (trans_cnt == 2) spi_sr = 16'h9ABC; // Temp
        else spi_sr = 16'hFFFF;
        
        miso = spi_sr[15];
        captured_rx = 16'h0000;
    end

    always @(posedge sclk) begin
        if (!cs_n) begin
            captured_rx = {captured_rx[14:0], mosi};
        end
    end

    always @(negedge sclk) begin
        if (!cs_n) begin
            spi_sr = {spi_sr[14:0], 1'b0};
            miso = spi_sr[15];
        end
    end

    always @(posedge cs_n) begin
        if (in_trans) begin
            $display("[%0t] [SPI Slave] Transaction complete. Received CMD: 0x%X", $time, captured_rx);
            if (trans_cnt == 2) trans_cnt = 0;
            else trans_cnt = trans_cnt + 1;
            in_trans = 0;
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
            paddr   = addr;
            psel    = 1'b1;
            penable = 1'b0;
            pwrite  = 1'b1;
            pwdata  = data;
            @(posedge clk);
            penable = 1'b1;
            @(posedge clk);
            psel    = 1'b0;
            penable = 1'b0;
            pwrite  = 1'b0;
        end
    endtask

    reg [31:0] read_val;
    task apb_read;
        input [11:0] addr;
        begin
            @(posedge clk);
            paddr   = addr;
            psel    = 1'b1;
            penable = 1'b0;
            pwrite  = 1'b0;
            @(posedge clk);
            penable = 1'b1;
            @(posedge clk);
            read_val = prdata;
            psel    = 1'b0;
            penable = 1'b0;
        end
    endtask

    //====================================================================
    // Main Test
    //====================================================================
    integer errors = 0;

    initial begin
        $dumpfile("sim/waves/tb_afe_bridge.vcd");
        $dumpvars(0, tb_afe_bridge);

        clk     = 0;
        rst_n   = 0;
        psel    = 0;
        penable = 0;
        pwrite  = 0;
        paddr   = 0;
        pwdata  = 0;
        miso    = 0;

        #50 rst_n = 1;
        #100;

        $display("--- Start AFE Bridge Test ---");

        // 1. Trigger sampling
        $display("1. Triggering sample by writing CTRL[0]=1");
        apb_write(12'h000, 32'h0000_0001);

        // 2. Test Block Write while busy
        $display("2. Attempting to write CTRL[0]=1 while busy (should be ignored)");
        apb_write(12'h000, 32'h0000_0001);
        
        apb_read(12'h000); // Read CTRL to check busy
        if (read_val[1] !== 1'b1) begin
            $display("ERROR: busy bit is not set during sampling!");
            errors = errors + 1;
        end else begin
            $display("SUCCESS: busy bit is set during sampling.");
        end

        // 3. Poll STATUS[0] data_valid
        $display("3. Polling for data_valid...");
        begin : poll_block
            fork
                begin
                    forever begin
                        apb_read(12'h010); // STATUS
                        if (read_val[0]) disable poll_block;
                        #100;
                    end
                end
                begin
                    #50000;
                    $display("ERROR: Timeout waiting for data_valid!");
                    errors = errors + 1;
                    disable poll_block;
                end
            join
        end

        // 4. Verify results
        $display("4. Checking ADC results...");
        
        apb_read(12'h004); // VOLTAGE
        if (read_val[15:0] !== 16'h1234) begin
            $display("ERROR: VOLTAGE mismatch. Expected 0x1234, got 0x%H", read_val[15:0]);
            errors = errors + 1;
        end else $display("SUCCESS: VOLTAGE matches (0x1234)");

        apb_read(12'h008); // CURRENT 
        if (read_val[15:0] !== 16'h5678) begin
            $display("ERROR: CURRENT mismatch. Expected 0x5678, got 0x%H", read_val[15:0]);
            errors = errors + 1;
        end else $display("SUCCESS: CURRENT matches (0x5678)");

        apb_read(12'h00C); // TEMP
        if (read_val[15:0] !== 16'h9ABC) begin
            $display("ERROR: TEMP mismatch. Expected 0x9ABC, got 0x%H", read_val[15:0]);
            errors = errors + 1;
        end else $display("SUCCESS: TEMP matches (0x9ABC)");

        if (errors == 0)
            $display("--- ALL TESTS PASSED ---");
        else
            $display("--- FAILED WITH %0d ERRORS ---", errors);

        #100 $finish;
    end

endmodule
`default_nettype wire
