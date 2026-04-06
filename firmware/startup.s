#============================================================================
# startup.s — PicoRV32 Bare-Metal Startup Code
#
# Thực hiện:
#   1. Set stack pointer (sp) về cuối SRAM (0x0004_0000 = 256KB)
#   2. Zero .bss section
#   3. Jump vào main()
#
# PicoRV32 boots from address 0x0000_0000.  The reset vector is
# the very first instruction in this file.
#
# Author: Embedded Firmware Engineer
# Date:   2026-04-06
#============================================================================

    .section .text.startup, "ax"
    .global _start
    .type   _start, @function

_start:
    #------------------------------------------------------------------
    # Step 1: Initialize the stack pointer.
    #
    # SRAM is 256KB: 0x0000_0000 .. 0x0003_FFFF
    # Stack grows downward from the top of SRAM.
    # We reserve the top 4KB (0x3F000..0x3FFFF) for stack.
    #------------------------------------------------------------------
    lui   sp, %hi(0x00010000)       # sp = 0x0001_0000 (top of 64KB SRAM)
    addi  sp, sp, %lo(0x00010000)

    #------------------------------------------------------------------
    # Step 2: Initialize the global pointer (gp).
    #
    # The global pointer is used for linker relaxation to access
    # small data sections (.sdata/.sbss) with shorter instructions.
    #------------------------------------------------------------------
    .option push
    .option norelax
    la    gp, __global_pointer$
    .option pop

    #------------------------------------------------------------------
    # Step 3: Zero the .bss section.
    #
    # .bss contains uninitialized global/static variables.
    # The C standard requires them to be zeroed before main().
    # __bss_start and __bss_end are defined in the linker script.
    #------------------------------------------------------------------
    la    t0, __bss_start           # t0 = start of .bss
    la    t1, __bss_end             # t1 = end of .bss
    bgeu  t0, t1, .bss_done        # Skip if .bss is empty

.bss_loop:
    sw    zero, 0(t0)               # Store zero at current address
    addi  t0, t0, 4                 # Advance 4 bytes (1 word)
    bltu  t0, t1, .bss_loop         # Loop until t0 >= t1

.bss_done:

    #------------------------------------------------------------------
    # Step 4: Copy .data section from LMA to VMA (if needed).
    #
    # In a pure-SRAM design (code loaded directly by JTAG/testbench),
    # .data is already at its VMA, so no copy is needed.
    # We include the logic anyway for completeness (e.g., XIP from flash).
    #------------------------------------------------------------------
    la    t0, __data_start          # VMA (destination in SRAM)
    la    t1, __data_end
    la    t2, __data_load           # LMA (source, e.g., in flash)
    bgeu  t0, t1, .data_done       # Skip if .data is empty
    beq   t0, t2, .data_done       # Skip if LMA == VMA (already in place)

.data_loop:
    lw    t3, 0(t2)                 # Load word from source (LMA)
    sw    t3, 0(t0)                 # Store to destination (VMA)
    addi  t0, t0, 4
    addi  t2, t2, 4
    bltu  t0, t1, .data_loop

.data_done:

    #------------------------------------------------------------------
    # Step 5: Call main().
    #
    # If main() returns, we fall into an infinite loop (halt).
    # PicoRV32 has no WFI instruction — tight loop is the only option.
    #------------------------------------------------------------------
    jal   ra, main

    #------------------------------------------------------------------
    # Halt: infinite loop if main() ever returns.
    #------------------------------------------------------------------
.halt:
    j     .halt

    .size _start, . - _start
