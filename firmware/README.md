# Firmware

Thư mục chứa firmware C chạy trên PicoRV32 CPU core trong Smart BMS IC.

## Cấu trúc

```
firmware/
├── main.c              # Entry point firmware
├── afe.c / afe.h       # AFE Bridge routines
├── bms_logic.c / .h    # BMS control & protection logic
├── mac.c / mac.h       # Hardware MAC Unit driver
├── nfc.c / nfc.h       # NFC Mailbox driver
├── security.c / .h     # Security Engine driver
├── bms_regs.h          # Memory-mapped register addresses & bitfields
├── startup.s           # Startup assembly (crt0)
├── bms.ld              # Linker script for PicoRV32
├── bms_fw.dis          # Disassembly output
├── hex_to_mem.py       # Helper script
└── Makefile            # Firmware build Makefile
```

## Toolchain

- **Compiler**: `riscv-none-elf-gcc` (RV32I/RV32IM)
- **Output**: `.hex` file để load vào testbench qua `$readmemh`
- **ABI**: ilp32

## Build

```bash
cd firmware/
make            # Build firmware (a.out, firmware.hex, bms_fw.dis)
make clean      # Clean build artifacts
```

## Memory Map

| Address Range         | Peripheral          |
|-----------------------|---------------------|
| `0x0000_0000`         | SRAM (256KB)        |
| `0x4000_1000`         | AFE Bridge          |
| `0x4000_2000`         | Security Engine     |
| `0x4000_3000`         | NFC Mailbox         |
| `0x4000_4000`         | AI / MAC Unit       |
