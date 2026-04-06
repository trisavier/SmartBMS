//============================================================================
// SPI Master — Reusable SPI Master Controller
//
// Description: Configurable SPI master supporting Mode 0 (CPOL=0, CPHA=0).
//              - SCLK idles low (CPOL=0).
//              - Data is shifted out on MOSI at falling edge of SCLK.
//              - Data is sampled from MISO at rising edge of SCLK.
//              - MSB-first bit ordering.
//
// Parameters:
//   CLK_DIV — SCLK divider. SCLK frequency = clk / (2 * CLK_DIV).
//             e.g., if clk is 50MHz and CLK_DIV=2, SCLK is 12.5MHz.
//             Wait, the formula `CLK_FREQ / (2*SPI_FREQ)` means:
//             50M / (2*10M) = 2.5 (rounded to 2 gives 12.5MHz, or 3 gives 8.33MHz).
//             This allows us to scale down the system clock to a slower SPI clock.
//
//   DATA_W  — Data width of each SPI transaction (default 16 bits).
//
// State Machine:
//   IDLE     : Wait for start signal.
//   LOAD     : Assert CS_n low, load shift register, wait half SCLK period.
//   TRANSFER : Toggle SCLK, shift output on falling, sample input on rising.
//   DONE     : Transfer complete, deassert CS_n, pulse done.
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module spi_master #(
    parameter CLK_DIV = 2,
    parameter DATA_W  = 16
) (
    input  wire              clk,
    input  wire              rst_n,

    // SPI signals
    output reg               sclk,
    output reg               mosi,
    input  wire              miso,
    output reg               cs_n,

    // Data / Control
    input  wire [DATA_W-1:0] tx_data,
    output reg  [DATA_W-1:0] rx_data,
    input  wire              start,
    output reg               busy,
    output reg               done
);

    localparam S_IDLE     = 2'd0;
    localparam S_LOAD     = 2'd1;
    localparam S_TRANSFER = 2'd2;
    localparam S_DONE     = 2'd3;

    reg [1:0] state;

    reg [31:0] clk_cnt;
    reg [31:0] bit_cnt;
    reg [DATA_W-1:0] shift_reg;
    
    // We use a shift register initialized with tx_data.
    // Since MSB goes first, we always drive MOSI with shift_reg[DATA_W-1].
    // Upon sampling at rising edge, we shift shift_reg left and shift MISO into LSB.

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            sclk      <= 1'b0;
            mosi      <= 1'b0;
            cs_n      <= 1'b1;
            rx_data   <= {DATA_W{1'b0}};
            busy      <= 1'b0;
            done      <= 1'b0;
            clk_cnt   <= 0;
            bit_cnt   <= 0;
            shift_reg <= {DATA_W{1'b0}};
        end else begin
            done <= 1'b0; // Default to pulse 1 cycle

            case (state)
                S_IDLE: begin
                    sclk <= 1'b0;
                    cs_n <= 1'b1;
                    mosi <= 1'b0;
                    busy <= 1'b0;
                    if (start) begin
                        shift_reg <= tx_data;
                        bit_cnt   <= DATA_W;
                        clk_cnt   <= 0;
                        busy      <= 1'b1;
                        cs_n      <= 1'b0; // Assert CS_n
                        state     <= S_LOAD;
                    end
                end

                S_LOAD: begin
                    // Wait for half clock cycle before SCLK toggles
                    if (clk_cnt == CLK_DIV - 1) begin
                        clk_cnt <= 0;
                        mosi    <= shift_reg[DATA_W-1]; // drive first bit
                        state   <= S_TRANSFER;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                S_TRANSFER: begin
                    // Toggle clock every CLK_DIV cycles
                    if (clk_cnt == CLK_DIV - 1) begin
                        clk_cnt <= 0;
                        sclk    <= ~sclk;

                        if (!sclk) begin
                            // SCLK is currently 0, changing to 1 -> Rising edge
                            // CPOL=0, CPHA=0: Sample data on rising edge
                            shift_reg <= {shift_reg[DATA_W-2:0], miso};
                        end else begin
                            // SCLK is currently 1, changing to 0 -> Falling edge
                            // CPOL=0, CPHA=0: Shift out new data on falling edge
                            mosi <= shift_reg[DATA_W-1];
                            bit_cnt <= bit_cnt - 1;
                            if (bit_cnt == 1) begin
                                state <= S_DONE;
                            end
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                S_DONE: begin
                    if (clk_cnt == CLK_DIV - 1) begin
                        clk_cnt <= 0;
                        sclk    <= 1'b0; // Return SCLK to idle
                        cs_n    <= 1'b1; // Release CS_n
                        rx_data <= shift_reg;
                        done    <= 1'b1;
                        busy    <= 1'b0;
                        state   <= S_IDLE;
                    end else begin
                        clk_cnt <= clk_cnt + 1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
`default_nettype wire
