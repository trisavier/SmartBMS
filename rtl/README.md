# RTL Source Files

Thư mục chứa toàn bộ mã nguồn RTL (Register Transfer Level) của Smart BMS IC.

## Cấu trúc

```
rtl/
├── top.v                 # Top-level SoC wrapper
├── top_io_wrapper.v      # Top-level IO wrapper
├── picorv32.v            # PicoRV32 RISC-V CPU core
├── afe_bridge.v          # AFE bridge interface
├── nfc_mailbox.v         # NFC Mailbox shared buffer
├── security_engine.v     # Cryptographic security engine
├── mac_unit.v            # Hardware MAC unit (AI processing)
├── i2c_master.v          # I2C master
├── spi_master.v          # SPI master
├── apb_interconnect.v    # APB interconnect logic
├── apb_pkg.vh            # APB package headers
├── apb_slave_stub.v      # APB slave stub
└── sram.v                # Embedded SRAM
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
