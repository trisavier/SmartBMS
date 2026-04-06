# Firmware

Thư mục chứa firmware C chạy trên PicoRV32 CPU core trong Smart BMS IC.

## Cấu trúc

```
firmware/
├── src/
│   ├── main.c            # Entry point firmware
│   ├── bms.c             # BMS control routines
│   ├── adc.c             # ADC read/calibration
│   ├── i2c.c             # I2C driver
│   └── protection.c     # Protection threshold config
├── include/
│   ├── bms.h             # BMS header
│   ├── adc.h             # ADC header
│   ├── i2c.h             # I2C header
│   ├── memmap.h          # Memory-mapped register addresses
│   └── config.h          # System configuration
├── linker.ld             # Linker script for PicoRV32
├── start.S               # Startup assembly (crt0)
└── Makefile              # Firmware build Makefile
```

## Toolchain

- **Compiler**: `riscv32-unknown-elf-gcc` (RV32I/RV32IM)
- **Output**: `.hex` file để load vào testbench qua `$readmemh`
- **ABI**: ilp32

## Build

```bash
cd firmware/
make            # Build firmware.hex
make clean      # Clean build artifacts
```

## Memory Map

| Address Range         | Peripheral          |
|-----------------------|---------------------|
| `0x0000_0000 - 0x0000_FFFF` | SRAM (64KB)  |
| `0x1000_0000`         | GPIO                |
| `0x2000_0000`         | ADC Interface       |
| `0x3000_0000`         | BMS Controller      |
| `0x4000_0000`         | I2C Master          |
| `0x5000_0000`         | SPI Slave           |
