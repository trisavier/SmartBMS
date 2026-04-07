//============================================================================
// Security Engine Testbench
//
// Description: Verifies the security_engine and i2c_master module.
//              Models an APB Master initiating encryption on the Security 
//              Engine and emulates the I2C Secure Element Slave which returns
//              data XOR'd with 0xFF.
//
// Tests:
//   1. Normal functionality (Write DIN, trigger, poll STATUS, read DOUT)
//   2. NACK handling / Error detection
//
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_security_engine;

    reg clk;
    reg rst_n;

    // APB Ports
    reg         psel;
    reg         penable;
    reg         pwrite;
    reg  [11:0] paddr;
    reg  [31:0] pwdata;
    wire [31:0] prdata;
    wire        pready;
    wire        pslverr;

    // I2C Ports (split signals from DUT)
    wire scl_o, scl_oe, sda_o, sda_oe;

    // Virtual I2C bus with pull-ups
    wire scl, sda;
    // Open-drain: drive low when oe=1 and o=0, else tri-state (pulled up)
    assign scl = (scl_oe && !scl_o) ? 1'b0 : 1'bz;
    assign sda = (sda_oe && !sda_o) ? 1'b0 : 1'bz;

    // Pull-up resistors for I2C
    pullup(scl);
    pullup(sda);

    // DUT
    security_engine u_dut (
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
        .scl_o   (scl_o),
        .scl_oe  (scl_oe),
        .scl_i   (scl),
        .sda_o   (sda_o),
        .sda_oe  (sda_oe),
        .sda_i   (sda)
    );

    // Clock gen 50MHz
    always #10 clk = ~clk;

    //====================================================================
    // Mock I2C Secure Element Slave
    //====================================================================
    reg sda_drv = 0;
    assign sda = sda_drv ? 1'b0 : 1'bz;

    reg start_flag = 0;
    
    // START condition
    always @(negedge sda) begin
        if (scl === 1'b1) begin
            start_flag <= 1;
            bcnt <= 0;
            bytex <= 0;
            sda_drv <= 0;
        end
    end
    
    // STOP condition
    always @(posedge sda) begin
        if (scl === 1'b1) begin
            start_flag <= 0;
            sda_drv <= 0;
        end
    end

    integer bcnt = 0;
    integer bytex = 0;
    reg [7:0] rx_shift = 0;
    reg is_read = 0;
    reg [7:0] slv_mem [0:15]; // Holds the XOR'd processed data

    always @(negedge scl) begin
        if (start_flag) begin
            if (bcnt == 8) begin
                // ACK Phase (bit 9)
                if (!is_read) begin
                    if (bytex == 0) begin
                        if (rx_shift[7:1] == 7'h55) begin
                            sda_drv <= 1; // ACK
                            is_read <= rx_shift[0];
                        end else begin
                            sda_drv <= 0; // NACK
                            start_flag <= 0; // Ignore
                        end
                    end else begin
                        sda_drv <= 1; // ACK data
                        if (bytex > 1) begin
                            // Store processed data
                            slv_mem[bytex - 2] <= rx_shift ^ 8'hFF;
                        end
                    end
                end else begin
                    // Master read: release SDA so master can ACK/NACK
                    sda_drv <= 0;
                end
            end else if (bcnt == 9) begin
                sda_drv <= 0;
                bcnt <= 0;
                bytex <= bytex + 1;
                // If read mode, pre-drive the first bit of the next byte
                if (is_read && bytex < 16) begin
                    sda_drv <= ~((slv_mem[bytex]) >> 7) & 1'b1;
                end
            end else begin
                // Bit shifting phase
                if (is_read && bytex > 0 && bytex <= 16) begin
                    sda_drv <= ~((slv_mem[bytex - 1]) >> (7 - bcnt)) & 1'b1;
                end else begin
                    sda_drv <= 0;
                end
            end
        end
    end

    always @(posedge scl) begin
        if (start_flag) begin
            if (bcnt < 8) begin
                rx_shift <= {rx_shift[6:0], sda};
                bcnt <= bcnt + 1;
            end else if (bcnt == 8) begin
                bcnt <= bcnt + 1;
            end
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
            psel    = 1;
            penable = 0;
            pwrite  = 1;
            pwdata  = data;
            @(posedge clk);
            penable = 1;
            @(posedge clk);
            psel    = 0;
            penable = 0;
            pwrite  = 0;
        end
    endtask

    reg [31:0] read_val;
    task apb_read;
        input [11:0] addr;
        begin
            @(posedge clk);
            paddr   = addr;
            psel    = 1;
            penable = 0;
            pwrite  = 0;
            @(posedge clk);
            penable = 1;
            @(posedge clk);
            read_val = prdata;
            psel    = 0;
            penable = 0;
        end
    endtask

    //====================================================================
    // Main Test Sequence
    //====================================================================
    integer errors = 0;

    initial begin
        $dumpfile("sim/waves/tb_security_engine.vcd");
        $dumpvars(0, tb_security_engine);

        clk     = 0;
        rst_n   = 0;
        psel    = 0;
        penable = 0;
        pwrite  = 0;
        paddr   = 0;
        pwdata  = 0;

        #50 rst_n = 1;
        #100;

        $display("--- Start Security Engine Test ---");

        // 1. Write DIN (4 words = 16 bytes)
        $display("1. Writing 16 bytes to DIN registers");
        apb_write(12'h00C, 32'h11223344); // DIN[0]
        apb_write(12'h010, 32'h55667788); // DIN[1]
        apb_write(12'h014, 32'h99AABBCC); // DIN[2]
        apb_write(12'h018, 32'hDDEEFF00); // DIN[3]

        // 2. Start Encryption Transaction
        $display("2. Triggering encryption (start=1, enc_dec=1)");
        apb_write(12'h000, 32'h0000_0003); // CTRL = 3

        // 3. Poll STATUS for done=1
        $display("3. Polling STATUS waiting for done...");
        begin : poll_done
            fork
                begin
                    forever begin
                        apb_read(12'h004); // Read STATUS
                        if (read_val[0]) disable poll_done; // done=1
                        #50000;
                    end
                end
                begin
                    #20000000; // Large timeout since I2C at 100kHz takes time
                    $display("ERROR: Timeout waiting for done!");
                    errors = errors + 1;
                    disable poll_done;
                end
            join
        end

        $display("   Done received! Checking DOUT...");

        // 4. Verify DOUT
        // Expected XOR 0xFF:
        // DIN[0] = 11223344 -> DOUT = EEDDCCBB
        // DIN[1] = 55667788 -> DOUT = AABB8877
        // DIN[2] = 99AABBCC -> DOUT = 66554433
        // DIN[3] = DDEEFF00 -> DOUT = 221100FF
        apb_read(12'h01C); // DOUT[0]
        if (read_val !== 32'hEEDDCCBB) begin $display("ERROR DOUT0. Expected EEDDCCBB got %H", read_val); errors++; end
        apb_read(12'h020); // DOUT[1]
        if (read_val !== 32'hAA998877) begin $display("ERROR DOUT1. Expected AA998877 got %H", read_val); errors++; end
        apb_read(12'h024); // DOUT[2]
        if (read_val !== 32'h66554433) begin $display("ERROR DOUT2. Expected 66554433 got %H", read_val); errors++; end
        apb_read(12'h028); // DOUT[3]
        if (read_val !== 32'h221100FF) begin $display("ERROR DOUT3. Expected 221100FF got %H", read_val); errors++; end

        // 5. Test Error Handling (Invalid Address)
        $display("5. Testing SE NACK and i2c_error flag");
        apb_write(12'h008, 32'h0000_0066); // Change SE_ADDR to invalid 0x66
        apb_write(12'h000, 32'h0000_0001); // Re-trigger
        
        begin : poll_err
            fork
                begin
                    forever begin
                        apb_read(12'h004); // STATUS
                        if (read_val[0] || read_val[1]) disable poll_err; // Wait for transaction end (which sets done or error flow)
                        #10000;
                    end
                end
                begin
                    #5000000;
                    $display("ERROR: Timeout waiting for error resolution!");
                    errors = errors + 1;
                    disable poll_err;
                end
            join
        end

        apb_read(12'h004); // Reread STATUS to check flags
        if (read_val[1] !== 1'b1) begin $display("ERROR: i2c_error not set!"); errors++; end
        if (read_val[2] !== 1'b1) begin $display("ERROR: se_nack not set!"); errors++; end

        if (errors == 0) $display("--- ALL TESTS PASSED ---");
        else $display("--- FAILED WITH %0d ERRORS ---", errors);

        #100 $finish;
    end

endmodule
`default_nettype wire
