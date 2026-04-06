# Smart BMS IC — PicoRV32 RISC-V SoC

An ASIC design project for a Smart Battery Management System IC built around the **PicoRV32** RISC-V processor core.

## Features

- **PicoRV32** RV32IMC CPU core
- Multi-cell battery voltage monitoring (ADC interface)
- Cell balancing controller
- Over-voltage / Under-voltage / Over-current protection
- I2C master for external sensor communication
- SPI slave for host MCU interface
- GPIO controller
- Memory-mapped peripheral bus

## Project Structure

```
smart-bms-ic/
├── rtl/              # RTL source (Verilog)
├── tb/               # Testbenches
├── firmware/          # C firmware for PicoRV32
├── sim/               # Simulation outputs (build, waves, logs)
├── constraints/       # Timing & design constraints
├── docs/              # Design documentation
├── picorv32.v         # PicoRV32 CPU core (reference)
├── Makefile           # Top-level build system
└── .gitignore
```

## Quick Start

```bash
# Run simulation
make sim TOP=tb_picorv32_top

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
