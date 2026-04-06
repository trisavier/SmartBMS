# Simulation

Thư mục chứa output của quá trình simulation.

## Cấu trúc

```
sim/
├── build/                # Compiled simulation binaries (iverilog output)
├── waves/                # VCD waveform files
├── logs/                 # Simulation log files
└── scripts/
    └── run_sim.sh        # Helper script chạy simulation
```

## Tool

- **Simulator**: Icarus Verilog (`iverilog` + `vvp`)
- **Waveform Viewer**: GTKWave (mở file `.vcd`)

## Sử dụng

```bash
# Chạy simulation từ thư mục gốc
make sim TOP=tb_picorv32_top

# Xem waveform
gtkwave sim/waves/tb_picorv32_top.vcd
```

## Lưu ý

- Thư mục `build/` và `waves/` nằm trong `.gitignore`
- File log được lưu với timestamp để truy vết
