/*============================================================================
 * bms.ld — PicoRV32 Linker Script for Smart BMS IC
 *
 * Memory layout:
 *   SRAM: 256 KB at 0x0000_0000 (code + data + bss + stack)
 *
 * Section placement:
 *   0x0000_0000  .text     (code — starts with reset vector)
 *   after .text  .rodata   (read-only data, const tables)
 *   after .rodata .data    (initialized global/static variables)
 *   after .data  .bss      (uninitialized globals, zeroed by startup)
 *   0x0003_F000  .stack    (4 KB stack, grows downward from 0x40000)
 *
 * The stack pointer is set by startup.s, not by the linker.
 * The linker script only defines symbol boundaries for .bss/.data
 * that startup.s uses during initialization.
 *
 * Author: Embedded Firmware Engineer
 * Date:   2026-04-06
 *==========================================================================*/

OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    /* Single SRAM serves as both instruction and data memory */
    SRAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K
}

SECTIONS
{
    /*----------------------------------------------------------------------
     * .text — Executable code
     * Starts at address 0, where PicoRV32 fetches the reset vector.
     *--------------------------------------------------------------------*/
    .text : ALIGN(4)
    {
        *(.text.startup)    /* startup.s code (reset vector) comes first */
        *(.text .text.*)    /* All other code                            */
    } > SRAM

    /*----------------------------------------------------------------------
     * .rodata — Read-only data (const arrays, string literals)
     *--------------------------------------------------------------------*/
    .rodata : ALIGN(4)
    {
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
    } > SRAM

    /*----------------------------------------------------------------------
     * .data — Initialized global/static variables
     *
     * In a pure-SRAM design, LMA == VMA (no copy needed).
     * For XIP designs, the data would be copied from flash LMA to SRAM VMA
     * by startup.s using __data_load / __data_start / __data_end symbols.
     *--------------------------------------------------------------------*/
    .data : ALIGN(4)
    {
        __data_start = .;
        __data_load  = LOADADDR(.data);
        *(.data .data.*)
        *(.sdata .sdata.*)

        /* Global pointer anchor (for linker relaxation) */
        __global_pointer$ = . + 0x800;

        __data_end = .;
    } > SRAM

    /*----------------------------------------------------------------------
     * .bss — Uninitialized global/static variables
     *
     * Zeroed by startup.s before main() is called.
     *--------------------------------------------------------------------*/
    .bss (NOLOAD) : ALIGN(4)
    {
        __bss_start = .;
        *(.bss .bss.*)
        *(.sbss .sbss.*)
        *(COMMON)
        __bss_end = .;
    } > SRAM

    /*----------------------------------------------------------------------
     * .stack — Reserved stack region (4 KB at end of SRAM)
     *
     * This is informational only — the actual SP is set in startup.s.
     * Placing it here prevents the linker from using this region for data.
     *--------------------------------------------------------------------*/
    .stack (NOLOAD) :
    {
        . = ALIGN(16);
        . = . + 4K;
    } > SRAM

    /*----------------------------------------------------------------------
     * Heap end marker (optional, for _sbrk if ever needed)
     *--------------------------------------------------------------------*/
    _end = .;
    PROVIDE(end = .);

    /* Discard unneeded sections */
    /DISCARD/ :
    {
        *(.eh_frame .eh_frame_hdr)
        *(.note .note.*)
        *(.comment)
    }
}
