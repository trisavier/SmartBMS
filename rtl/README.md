# RTL Source Files

Thư mục chứa toàn bộ mã nguồn RTL (Register Transfer Level) của Smart BMS IC.

## Cấu trúc

```
rtl/
├── picorv32_top.v        # Top-level SoC wrapper
├── picorv32.v            # PicoRV32 RISC-V CPU core
├── bms_controller.v      # BMS control logic
├── adc_interface.v       # ADC interface module
├── cell_balancer.v       # Cell balancing controller
├── protection_logic.v    # Over-voltage/under-voltage/over-current protection
├── i2c_master.v          # I2C master for external communication
├── spi_slave.v           # SPI slave interface
├── gpio_controller.v     # GPIO controller
├── memory_map.v          # Memory-mapped register file
└── bus_interconnect.v    # Wishbone/simple bus interconnect
```

## Quy ước đặt tên

- Tên module trùng với tên file (snake_case)
- Tất cả tín hiệu dùng `snake_case`
- Parameter dùng `UPPER_CASE`
- Clock: `clk`, Reset: `rst_n` (active-low)

## Coding Guidelines

- Sử dụng Verilog-2005 (`default_nettype none`)
- Mỗi file chỉ chứa 1 module chính
- Comment header với mô tả module, author, date
