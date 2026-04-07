//============================================================================
// Security Engine — Smart BMS IC
//
// Description: APB3 slave wrapper at base 0x4000_2000 that interfaces with 
//              an external Secure Element chip via I2C to perform AES/ECDSA.
//              RISC-V writes 16 bytes, triggers start, engine handles I2C
//              tx/rx, returning 16 processed bytes.
//
// Register Map (offset from base):
//   0x00 — CTRL:     [0]=start, [1]=enc_dec (1=enc/0=dec), [2]=busy (RO)
//   0x04 — STATUS:   [0]=done, [1]=i2c_error, [2]=se_nack (RO)
//   0x08 — SE_ADDR:  7-bit I2C address (default 0x55)
//   0x0C..0x18 — DIN[0-3]:  128-bit data input (16 bytes)
//   0x1C..0x28 — DOUT[0-3]: 128-bit data output (16 bytes)
//
// FSM: IDLE -> START -> ADDR_W -> CMD -> TX_DATA (x16) -> 
//      STOP -> (Optional Delay) -> START -> ADDR_R -> RX_DATA (x16) -> STOP -> DONE
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module security_engine (
    input  wire        clk,
    input  wire        rst_n,

    // APB Slave Interface
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [11:0] paddr,
    input  wire [31:0] pwdata,
    output reg  [31:0] prdata,
    output wire        pready,
    output wire        pslverr,

    // I2C Interface to Secure Element (Split for Tri-state buffer at top)
    output wire        scl_o,
    output wire        scl_oe,
    input  wire        scl_i,
    output wire        sda_o,
    output wire        sda_oe,
    input  wire        sda_i
);

    assign pready  = 1'b1;
    assign pslverr = 1'b0;

    //====================================================================
    // Registers & APB Logic
    //====================================================================
    reg        start_cmd_r;
    reg        enc_dec_r;
    reg        busy_r;
    reg        done_r;
    reg        i2c_error_r;
    reg        se_nack_r;
    reg [6:0]  se_addr_r;

    reg [7:0]  din_array  [0:15];
    reg [7:0]  dout_array [0:15];

    // APB Write
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start_cmd_r <= 1'b0;
            enc_dec_r   <= 1'b0; // Default decrypt (0)
            se_addr_r   <= 7'h55;
            
            // Initialize arrays for cleanliness
            din_array[0] <= 0; din_array[1] <= 0; din_array[2] <= 0; din_array[3] <= 0;
            din_array[4] <= 0; din_array[5] <= 0; din_array[6] <= 0; din_array[7] <= 0;
            din_array[8] <= 0; din_array[9] <= 0; din_array[10]<= 0; din_array[11]<= 0;
            din_array[12]<= 0; din_array[13]<= 0; din_array[14]<= 0; din_array[15]<= 0;
        end else begin
            // Self-clearing start pulse
            if (start_cmd_r) start_cmd_r <= 1'b0;

            if (psel && penable && pwrite) begin
                case (paddr[5:2])
                    4'h0: begin // CTRL
                        if (!busy_r && pwdata[0]) start_cmd_r <= 1'b1;
                        enc_dec_r <= pwdata[1];
                    end
                    // 4'h1 is STATUS (Read Only)
                    4'h2: begin // SE_ADDR
                        se_addr_r <= pwdata[6:0];
                    end
                    // DIN
                    4'h3: begin din_array[0]<=pwdata[7:0]; din_array[1]<=pwdata[15:8]; din_array[2]<=pwdata[23:16]; din_array[3]<=pwdata[31:24]; end
                    4'h4: begin din_array[4]<=pwdata[7:0]; din_array[5]<=pwdata[15:8]; din_array[6]<=pwdata[23:16]; din_array[7]<=pwdata[31:24]; end
                    4'h5: begin din_array[8]<=pwdata[7:0]; din_array[9]<=pwdata[15:8]; din_array[10]<=pwdata[23:16]; din_array[11]<=pwdata[31:24]; end
                    4'h6: begin din_array[12]<=pwdata[7:0]; din_array[13]<=pwdata[15:8]; din_array[14]<=pwdata[23:16]; din_array[15]<=pwdata[31:24]; end
                endcase
            end
        end
    end

    // APB Read
    always @(*) begin
        prdata = 32'h0;
        if (psel && !pwrite) begin
            case (paddr[5:2])
                4'h0: prdata = {29'h0, busy_r, enc_dec_r, 1'b0};
                4'h1: prdata = {29'h0, se_nack_r, i2c_error_r, done_r};
                4'h2: prdata = {25'h0, se_addr_r};
                // DIN
                4'h3: prdata = {din_array[3], din_array[2], din_array[1], din_array[0]};
                4'h4: prdata = {din_array[7], din_array[6], din_array[5], din_array[4]};
                4'h5: prdata = {din_array[11], din_array[10], din_array[9], din_array[8]};
                4'h6: prdata = {din_array[15], din_array[14], din_array[13], din_array[12]};
                // DOUT
                4'h7: prdata = {dout_array[3], dout_array[2], dout_array[1], dout_array[0]};
                4'h8: prdata = {dout_array[7], dout_array[6], dout_array[5], dout_array[4]};
                4'h9: prdata = {dout_array[11], dout_array[10], dout_array[9], dout_array[8]};
                4'hA: prdata = {dout_array[15], dout_array[14], dout_array[13], dout_array[12]};
                default: prdata = 32'h0;
            endcase
        end
    end

    //====================================================================
    // I2C Master Interface
    //====================================================================
    reg        i2c_start;
    reg        i2c_stop;
    reg        i2c_write;
    reg        i2c_read;
    reg        i2c_ack_in;
    reg  [7:0] i2c_wr_data;
    wire [7:0] i2c_rd_data;
    wire       i2c_busy;
    wire       i2c_done;
    wire       i2c_ack_err;

    i2c_master #(
        `ifdef SIMULATION
        .CLK_DIV(2) // Fast I2C for simulation
        `else
        .CLK_DIV(125) // 50M / (4*100k) = 125
        `endif
    ) u_i2c (
        .clk       (clk),
        .rst_n     (rst_n),
        .scl_o     (scl_o),
        .scl_oe    (scl_oe),
        .scl_i     (scl_i),
        .sda_o     (sda_o),
        .sda_oe    (sda_oe),
        .sda_i     (sda_i),
        .start_cmd (i2c_start),
        .stop_cmd  (i2c_stop),
        .write_cmd (i2c_write),
        .read_cmd  (i2c_read),
        .ack_in    (i2c_ack_in),
        .wr_data   (i2c_wr_data),
        .rd_data   (i2c_rd_data),
        .busy      (i2c_busy),
        .byte_done (i2c_done),
        .ack_err   (i2c_ack_err)
    );

    //====================================================================
    // Main Orchestration FSM
    //====================================================================
    localparam F_IDLE     = 4'd0;
    localparam F_START_W  = 4'd1;
    localparam F_ADDR_W   = 4'd2;
    localparam F_CMD      = 4'd3;
    localparam F_DATA_W   = 4'd4;
    localparam F_STOP_1   = 4'd5;
    localparam F_START_R  = 4'd6;
    localparam F_ADDR_R   = 4'd7;
    localparam F_DATA_R   = 4'd8;
    localparam F_STOP_2   = 4'd9;
    localparam F_ERROR    = 4'd10;
    localparam F_DONE     = 4'd11;

    reg [3:0] state;
    reg [4:0] byte_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= F_IDLE;
            busy_r      <= 0;
            done_r      <= 0;
            i2c_error_r <= 0;
            se_nack_r   <= 0;
            byte_cnt    <= 0;
            
            i2c_start   <= 0;
            i2c_stop    <= 0;
            i2c_write   <= 0;
            i2c_read    <= 0;
            i2c_wr_data <= 0;
            i2c_ack_in  <= 0;
        end else begin
            // Clear single-cycle trigger signals to I2C master
            i2c_start <= 0; i2c_stop <= 0; i2c_write <= 0; i2c_read <= 0;

            if (state == F_IDLE) begin
                if (start_cmd_r) begin
                    busy_r      <= 1;
                    done_r      <= 0;
                    i2c_error_r <= 0;
                    se_nack_r   <= 0;
                    state       <= F_START_W;
                    i2c_start   <= 1;
                end
            end else if (i2c_done) begin
                // React to completion of previous sub-operation
                case (state)
                    F_START_W: begin
                        i2c_write   <= 1;
                        i2c_wr_data <= {se_addr_r, 1'b0}; // Address + Write
                        state       <= F_ADDR_W;
                    end
                    F_ADDR_W: begin
                        if (i2c_ack_err) begin
                            i2c_stop    <= 1;
                            se_nack_r   <= 1;
                            i2c_error_r <= 1;
                            state       <= F_STOP_2;
                        end else begin
                            i2c_write   <= 1;
                            i2c_wr_data <= enc_dec_r ? 8'h01 : 8'h02; // CMD 1=Enc, 2=Dec
                            state       <= F_CMD;
                        end
                    end
                    F_CMD: begin
                        if (i2c_ack_err) begin
                            i2c_stop    <= 1;
                            i2c_error_r <= 1;
                            state       <= F_STOP_2;
                        end else begin
                            byte_cnt    <= 0;
                            i2c_write   <= 1;
                            i2c_wr_data <= din_array[0];
                            state       <= F_DATA_W;
                        end
                    end
                    F_DATA_W: begin
                        if (i2c_ack_err) begin
                            i2c_stop    <= 1;
                            i2c_error_r <= 1;
                            state       <= F_STOP_2;
                        end else begin
                            if (byte_cnt == 15) begin
                                i2c_stop <= 1;
                                state    <= F_STOP_1;
                            end else begin
                                byte_cnt    <= byte_cnt + 1;
                                i2c_write   <= 1;
                                i2c_wr_data <= din_array[byte_cnt + 1];
                            end
                        end
                    end
                    F_STOP_1: begin
                        // Assuming SE processes fast enough for a turnaround without delay
                        i2c_start <= 1;
                        state     <= F_START_R;
                    end
                    F_START_R: begin
                        i2c_write   <= 1;
                        i2c_wr_data <= {se_addr_r, 1'b1}; // Address + Read
                        state       <= F_ADDR_R;
                    end
                    F_ADDR_R: begin
                        if (i2c_ack_err) begin
                            i2c_stop    <= 1;
                            se_nack_r   <= 1;
                            i2c_error_r <= 1;
                            state       <= F_STOP_2;
                        end else begin
                            byte_cnt   <= 0;
                            i2c_read   <= 1;
                            i2c_ack_in <= 0; // ACK the incoming bytes
                            state      <= F_DATA_R;
                        end
                    end
                    F_DATA_R: begin
                        dout_array[byte_cnt] <= i2c_rd_data;
                        if (byte_cnt == 15) begin
                            i2c_stop <= 1;
                            state    <= F_STOP_2;
                        end else begin
                            byte_cnt   <= byte_cnt + 1;
                            i2c_read   <= 1;
                            i2c_ack_in <= (byte_cnt == 14) ? 1'b1 : 1'b0; // NACK the last read
                        end
                    end
                    F_STOP_2: begin
                        state     <= F_DONE;
                    end
                    F_DONE: begin
                        busy_r <= 0;
                        if (!i2c_error_r) done_r <= 1;
                        state  <= F_IDLE;
                    end
                    default: state <= F_IDLE;
                endcase
            end else if (state == F_DONE && !i2c_done) begin
                 // Handle F_DONE immediately, it requires no i2c cycle waiting
                 busy_r <= 0;
                 if (!i2c_error_r) done_r <= 1;
                 state  <= F_IDLE;
            end
        end
    end

endmodule
`default_nettype wire
