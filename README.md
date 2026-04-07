# Smart BMS IC — PicoRV32 RISC-V SoC

An ASIC design project for a Smart Battery Management System IC built around the **PicoRV32** RISC-V processor core.

## Features

- **PicoRV32** RV32IMC CPU core
- **AFE Bridge** for analog front-end communication (Battery monitoring & protection)
- **NFC Mailbox** for internal state access and wireless configuration
- **Security Engine** for cryptographic operations and secure communication
- **Hardware MAC Unit** for accelerated multiply-accumulate operations
- **I2C & SPI Master** for external sensor and peripheral communication
- **APB Interconnect** (Memory-mapped peripheral bus)
- Embedded **SRAM**

## Project Structure

```
SmartBMS/
├── rtl/              # RTL source (Verilog)
├── tb/               # Testbenches
├── firmware/         # C firmware for PicoRV32
├── sim/              # Simulation outputs (build, waves, logs)
├── syn/              # Synthesis scripts & outputs
├── openlane/         # OpenLane physical design configuration
├── constraints/      # Timing & design constraints
├── docs/             # Design documentation
├── picorv32.v        # PicoRV32 CPU core (reference)
├── Makefile          # Top-level build system
└── .gitignore
```

## Quick Start

```bash
# Run top-level simulation
make sim TOP=tb_top

# Or run individual module simulations (e.g., NFC Mailbox, Security Engine)
make sim TOP=tb_nfc_mailbox

# Lint check
make lint

# Clean artifacts
make clean

# Show all targets
make help
```

## Toolchain Requirements

| Tool             | Version   | Purpose              |
|------------------|-----------|----------------------|
| Icarus Verilog   | ≥ 11.0    | RTL simulation       |
| Verilator        | ≥ 4.0     | Lint / static check  |
| GTKWave          | ≥ 3.3     | Waveform viewer      |
| RISC-V GCC       | ≥ 12.0    | Firmware compilation |

## License

Proprietary — Internal use only.
