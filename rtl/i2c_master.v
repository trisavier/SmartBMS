//============================================================================
// I2C Master — Reusable Byte-Level Controller
//
// Description: Generic I2C master handling START, STOP, Write Byte, and 
//              Read Byte with ACK/NACK processing.
//
// Features:
// - Clock divider generates 4x I2C frequency ticks
// - Supports clock stretching conceptually by waiting for SCL (not implemented here 
//   for simplicity, but easy to add)
// - Open-drain simulation via tri-state buffers for SCL and SDA
//
// State machine details:
//   IDLE, START, STOP, WRITE, READ.
//   Each bit takes 4 steps (phases): 0: SDA setup, 1: SCL high, 2: Sample, 3: SCL fall
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module i2c_master #(
    parameter CLK_DIV = 125 // 50MHz / (4 * 100kHz)
) (
    input  wire       clk,
    input  wire       rst_n,

    // I2C Pins (tri-state)
    inout  wire       scl,
    inout  wire       sda,

    // Commands
    input  wire       start_cmd,
    input  wire       stop_cmd,
    input  wire       write_cmd,
    input  wire       read_cmd,
    input  wire       ack_in,     // 0=ACK, 1=NACK (for Read)
    input  wire [7:0] wr_data,
    
    // Status / Outputs
    output reg  [7:0] rd_data,
    output reg        busy,
    output reg        byte_done,  // Pulsed 1 cycle when command finishes
    output reg        ack_err     // 1 if NACK received during write
);

    //====================================================================
    // Tri-State I/O Driving
    //====================================================================
    // Emulate open-drain: drive 0 to pull low, drive Z to let pull-up make it High
    reg scl_en;
    reg scl_out;
    reg sda_en;
    reg sda_out;

    assign scl = (scl_en && scl_out == 1'b0) ? 1'b0 : 1'bz;
    assign sda = (sda_en && sda_out == 1'b0) ? 1'b0 : 1'bz;

    wire scl_in = (scl === 1'b0) ? 1'b0 : 1'b1;
    wire sda_in = (sda === 1'b0) ? 1'b0 : 1'b1;

    //====================================================================
    // Internal States
    //====================================================================
    localparam ST_IDLE  = 3'd0;
    localparam ST_START = 3'd1;
    localparam ST_STOP  = 3'd2;
    localparam ST_WRITE = 3'd3;
    localparam ST_READ  = 3'd4;

    reg [2:0]  state;
    reg [15:0] div_cnt;
    reg [1:0]  step;
    reg [3:0]  bit_cnt;
    reg [7:0]  shift_reg;

    //====================================================================
    // FSM
    //====================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= ST_IDLE;
            div_cnt   <= 0;
            step      <= 0;
            bit_cnt   <= 0;
            shift_reg <= 0;
            rd_data   <= 0;
            busy      <= 0;
            byte_done <= 0;
            ack_err   <= 0;
            scl_en    <= 0;
            scl_out   <= 0;
            sda_en    <= 0;
            sda_out   <= 0;
        end else begin
            // Default pulse clear
            byte_done <= 0;

            if (state == ST_IDLE) begin
                div_cnt <= 0;
                step    <= 0;
                if (start_cmd) begin
                    state <= ST_START; busy <= 1;
                end else if (stop_cmd) begin
                    state <= ST_STOP; busy <= 1;
                end else if (write_cmd) begin
                    state <= ST_WRITE; busy <= 1; bit_cnt <= 0; shift_reg <= wr_data; ack_err <= 0;
                end else if (read_cmd) begin
                    state <= ST_READ; busy <= 1; bit_cnt <= 0;
                end
            end else begin
                // 4x Tick Generator
                if (div_cnt == CLK_DIV - 1) begin
                    div_cnt <= 0;

                    // I2C Action Phase
                    case (state)
                        // ── START Condition ────────────────────────────────
                        ST_START: begin
                            case (step)
                                0: begin scl_en<=0; sda_en<=0; end // Both High
                                1: begin sda_en<=1; sda_out<=0; end // SDA Falls
                                2: begin /* hold */ end
                                3: begin scl_en<=1; scl_out<=0; end // SCL Falls
                            endcase
                            if (step == 3) begin
                                state <= ST_IDLE; byte_done <= 1; busy <= 0;
                            end
                            step <= step + 1;
                        end

                        // ── STOP Condition ─────────────────────────────────
                        ST_STOP: begin
                            case (step)
                                0: begin scl_en<=1; scl_out<=0; sda_en<=1; sda_out<=0; end
                                1: begin scl_en<=0; end             // SCL Rises
                                2: begin sda_en<=0; end             // SDA Rises (STOP condition)
                                3: begin /* hold */ end
                            endcase
                            if (step == 3) begin
                                state <= ST_IDLE; byte_done <= 1; busy <= 0;
                            end
                            step <= step + 1;
                        end

                        // ── WRITE Byte ─────────────────────────────────────
                        ST_WRITE: begin
                            case (step)
                                0: begin 
                                    // SCL is Low -> change SDA
                                    if (bit_cnt < 8) begin
                                        sda_en <= 1; sda_out <= shift_reg[7]; // MSB first
                                    end else begin
                                        sda_en <= 0; // Release SDA to read ACK
                                    end
                                end
                                1: begin scl_en <= 0; end // SCL Rises
                                2: begin 
                                    if (bit_cnt == 8) ack_err <= sda_in; // High means NACK
                                end 
                                3: begin 
                                    scl_en <= 1; scl_out <= 0; // SCL Falls
                                    if (bit_cnt < 8) shift_reg <= {shift_reg[6:0], 1'b0};
                                end
                            endcase

                            if (step == 3) begin
                                if (bit_cnt == 8) begin
                                    state <= ST_IDLE; byte_done <= 1; busy <= 0;
                                end else begin
                                    bit_cnt <= bit_cnt + 1;
                                end
                            end
                            step <= step + 1;
                        end

                        // ── READ Byte ──────────────────────────────────────
                        ST_READ: begin
                            case (step)
                                0: begin 
                                    if (bit_cnt < 8) begin
                                        sda_en <= 0; // Release SDA for Slaves to drive
                                    end else begin
                                        sda_en <= 1; sda_out <= ack_in; // Master drives ACK/NACK
                                    end
                                end
                                1: begin scl_en <= 0; end // SCL Rises
                                2: begin 
                                    if (bit_cnt < 8) shift_reg <= {shift_reg[6:0], sda_in};
                                end 
                                3: begin 
                                    scl_en <= 1; scl_out <= 0; // SCL Falls
                                end
                            endcase

                            if (step == 3) begin
                                if (bit_cnt == 8) begin
                                    state <= ST_IDLE; byte_done <= 1; busy <= 0; rd_data <= shift_reg;
                                end else begin
                                    bit_cnt <= bit_cnt + 1;
                                end
                            end
                            step <= step + 1;
                        end
                    endcase
                end else begin
                    div_cnt <= div_cnt + 1;
                end
            end
        end
    end

endmodule
`default_nettype wire
