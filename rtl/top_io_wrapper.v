//============================================================================
// Top IO Wrapper for Smart BMS IC 
// Connects the synthesized OpenLane core to SkyWater 130nm pad cells.
//============================================================================

`timescale 1ns / 1ps
`default_nettype none

module top_io_wrapper (
    // Example: Assuming clk, resetn, etc. also get pads
    inout wire external_clk,
    inout wire external_resetn,

    // I2C Open-Drain signals connected directly to PCB lines
    inout wire external_se_scl,
    inout wire external_se_sda
);

    // Internal signals between pads and core
    wire core_clk_in;
    wire core_resetn_in;
    
    // Split signals from the core for I2C
    wire core_se_scl_o;
    wire core_se_scl_oe;
    wire core_se_scl_i;
    
    wire core_se_sda_o;
    wire core_se_sda_oe;
    wire core_se_sda_i;

    // ... (Instantiate pads for SPI, NFC, MAC, Trap here) ...

    //========================================================================
    // I2C Pad Instantiations using sky130_fd_io__gpiov2
    //========================================================================
    // The gpiov2 macro ports config configures to standard INOUT:
        // oe_n: output enable active low (so we invert our _oe)
        // inp_dis: input disable
        // out: the signal being driven to the pad
        // in: the signal read from the pad
        // pad: the physical I/O pin
        //
        // Note: For Open-Drain I2C, output is driven to 0 when _o=0 and _oe=1.
        // If _oe=0, output is Z.
        // Since the core produces oe (active high) but gpiov2 uses oe_n (active low),
        // we invert it.

    sky130_fd_io__top_gpiov2 pad_se_scl (
        .PAD      (external_se_scl), 
        .OE_N     (~core_se_scl_oe),  // Output Enable is Active Low
        .OUT      (core_se_scl_o),    // Core Output
        .IN_H     (core_se_scl_i),    // Core Input
        .INP_DIS  (1'b0),             // Input Always Enabled
        /* VDD, VSS, VDDIO, VSSIO, etc. are implicitly connected by global nets or declared manually here */
        .VTRIP_SEL(1'b0),             // Standard threshold
        .HLD_OVR  (1'b0),             // No hold override
        .SLOW     (1'b0),             // Standard slew
        .ENABLE_H (1'b1),             // Enable Pull/Hold circuitry
        .ENABLE_INP_H(1'b0),
        .ENABLE_VDDA_H(1'b0),
        .ENABLE_VSWITCH_H(1'b0),
        .ENABLE_VDDIO(1'b1)
    );

    sky130_fd_io__top_gpiov2 pad_se_sda (
        .PAD      (external_se_sda), 
        .OE_N     (~core_se_sda_oe),
        .OUT      (core_se_sda_o),
        .IN_H     (core_se_sda_i),
        .INP_DIS  (1'b0),
        .VTRIP_SEL(1'b0),
        .HLD_OVR  (1'b0),
        .SLOW     (1'b0),
        .ENABLE_H (1'b1),
        .ENABLE_INP_H(1'b0),
        .ENABLE_VDDA_H(1'b0),
        .ENABLE_VSWITCH_H(1'b0),
        .ENABLE_VDDIO(1'b1)
    );

    //========================================================================
    // Core Instantiation
    //========================================================================
    top u_core_top (
        .clk          (core_clk_in),
        .resetn       (core_resetn_in),
        
        // I2C Tri-State signals (now completely synthesized clean inside core)
        .se_scl_o     (core_se_scl_o),
        .se_scl_oe    (core_se_scl_oe),
        .se_scl_i     (core_se_scl_i),
        .se_sda_o     (core_se_sda_o),
        .se_sda_oe    (core_se_sda_oe),
        .se_sda_i     (core_se_sda_i)
        
        // ... (other ports) ...
    );

endmodule
`default_nettype wire
