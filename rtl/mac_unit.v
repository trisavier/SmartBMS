//============================================================================
// MAC Unit — Hardware Multiply-Accumulate Accelerator
//
// Mô tả: APB slave tại 0x4000_4000, thực hiện phép MAC:
//         RESULT = ACCUM + (OP_A × OP_B)
//         trong đó OP_A, OP_B là 16-bit signed.
//
// Ứng dụng BMS: Tính SOH/SOC score dạng weighted sum:
//   SOH = w1×V + w2×I + w3×T + w4×cycle_count
//   VD: w1=0x0100 (256), V=0x0ABC (2748) → product = 703,488
//       Firmware nạp từng cặp (w, sensor) rồi accumulate.
//
// Tại sao dùng $signed() trong Verilog:
//   Verilog mặc định coi reg/wire là unsigned. Dùng $signed()
//   ép toán hạng sang signed arithmetic, đảm bảo phép nhân
//   cho kết quả đúng khi toán hạng âm (VD: -1 × 5 = -5).
//
// Overflow detection (32-bit signed):
//   Khi cộng hai số cùng dấu mà kết quả trái dấu → overflow.
//   overflow = (accum_sign == product_sign) && (result_sign != accum_sign)
//
// Register Map (offset from 0x4000_4000):
//   0x00 — CTRL:    [0]=start, [1]=acc_clear, [2]=busy (RO)
//   0x04 — OP_A:    [15:0] signed operand A (weight)
//   0x08 — OP_B:    [15:0] signed operand B (sensor value)
//   0x0C — ACCUM:   [31:0] accumulator (R/W — write to preset)
//   0x10 — RESULT:  [31:0] = ACCUM + OP_A*OP_B (RO)
//   0x14 — STATUS:  [0]=done, [1]=overflow
//
// Latency: 2 cycles from start=1 to done=1 (IDLE→COMPUTE→DONE).
//
// Author: RTL Engineer
// Date:   2026-04-06
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module mac_unit (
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
    output wire        pslverr
);

    assign pready  = 1'b1;
    assign pslverr = 1'b0;

    //====================================================================
    // Register Address Decode — paddr[4:2] selects register
    //====================================================================
    localparam REG_CTRL   = 3'h0; // 0x00
    localparam REG_OP_A   = 3'h1; // 0x04
    localparam REG_OP_B   = 3'h2; // 0x08
    localparam REG_ACCUM  = 3'h3; // 0x0C
    localparam REG_RESULT = 3'h4; // 0x10
    localparam REG_STATUS = 3'h5; // 0x14

    wire [2:0] reg_sel = paddr[4:2];

    //====================================================================
    // Data Registers
    //====================================================================
    reg signed [15:0] op_a_r;      // Operand A (weight)
    reg signed [15:0] op_b_r;      // Operand B (sensor value)
    reg signed [31:0] accum_r;     // Running accumulator
    reg signed [31:0] result_r;    // Latest ACCUM + A*B
    reg               done_r;      // Pulse: MAC complete
    reg               overflow_r;  // Sticky overflow flag

    //====================================================================
    // FSM
    //====================================================================
    localparam S_IDLE    = 2'd0;
    localparam S_COMPUTE = 2'd1;
    localparam S_DONE    = 2'd2;

    reg [1:0] state;
    reg       busy_r;
    reg       start_r;     // Self-clearing trigger
    reg       acc_clear_r; // Self-clearing clear

    //====================================================================
    // Multiply result — 16×16 signed = 32-bit signed
    //====================================================================
    // $signed() ensures Verilog performs signed multiplication.
    // Without it, the operands would be treated as unsigned even
    // though we declared them as signed, because concatenation
    // and bit-select operations strip the signed attribute.
    wire signed [31:0] product = $signed(op_a_r) * $signed(op_b_r);

    //====================================================================
    // APB Write Logic
    //====================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start_r     <= 1'b0;
            acc_clear_r <= 1'b0;
            op_a_r      <= 16'sh0;
            op_b_r      <= 16'sh0;
        end else begin
            // Self-clearing pulses
            if (start_r)     start_r     <= 1'b0;
            if (acc_clear_r) acc_clear_r <= 1'b0;

            if (psel && penable && pwrite) begin
                case (reg_sel)
                    REG_CTRL: begin
                        if (pwdata[0] && !busy_r) start_r <= 1'b1;
                        if (pwdata[1]) acc_clear_r <= 1'b1;
                    end
                    REG_OP_A:  op_a_r <= $signed(pwdata[15:0]);
                    REG_OP_B:  op_b_r <= $signed(pwdata[15:0]);
                    // Preset is handled in the FSM block Below
                endcase
            end
        end
    end

    //====================================================================
    // APB Read Logic
    //====================================================================
    always @(*) begin
        prdata = 32'h0;
        if (psel && !pwrite) begin
            case (reg_sel)
                REG_CTRL:   prdata = {29'd0, busy_r, 1'b0, 1'b0};
                REG_OP_A:   prdata = {{16{op_a_r[15]}}, op_a_r}; // Sign-extend
                REG_OP_B:   prdata = {{16{op_b_r[15]}}, op_b_r};
                REG_ACCUM:  prdata = accum_r;
                REG_RESULT: prdata = result_r;
                REG_STATUS: prdata = {30'd0, overflow_r, done_r};
                default:    prdata = 32'h0;
            endcase
        end
    end

    //====================================================================
    // MAC FSM + Datapath
    //====================================================================
    // Overflow detection for signed addition:
    //   When adding two numbers of the same sign and getting
    //   the opposite sign, overflow has occurred.
    //   pos + pos = neg → overflow
    //   neg + neg = pos → overflow
    //
    wire ov_detect;
    wire signed [31:0] sum = accum_r + product;
    // Overflow: accum and product have same sign, but sum has different sign
    assign ov_detect = (~(accum_r[31] ^ product[31])) & (accum_r[31] ^ sum[31]);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            busy_r     <= 1'b0;
            done_r     <= 1'b0;
            overflow_r <= 1'b0;
            accum_r    <= 32'sh0;
            result_r   <= 32'sh0;
        end else begin
            // Accumulator clear (priority over compute)
            if (acc_clear_r) begin
                accum_r    <= 32'sh0;
                result_r   <= 32'sh0;
                overflow_r <= 1'b0;
                done_r     <= 1'b0;
            end else if (psel && penable && pwrite && (reg_sel == REG_ACCUM)) begin
                accum_r <= $signed(pwdata);
            end
            
            if (start_r) begin
                done_r <= 1'b0;
            end

            case (state)
                S_IDLE: begin
                    if (start_r) begin
                        busy_r <= 1'b1;
                        state  <= S_COMPUTE;
                    end
                end

                // COMPUTE: perform multiply + accumulate in one cycle
                S_COMPUTE: begin
                    result_r   <= sum;
                    accum_r    <= sum;
                    overflow_r <= overflow_r | ov_detect;
                    state      <= S_DONE;
                end

                // DONE: signal completion, return to idle
                S_DONE: begin
                    done_r <= 1'b1;
                    busy_r <= 1'b0;
                    state  <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
`default_nettype wire
