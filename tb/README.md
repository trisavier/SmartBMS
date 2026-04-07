# Testbench Files

Thư mục chứa các testbench để verify từng module và toàn bộ hệ thống Smart BMS IC.

## Cấu trúc

```
tb/
├── tb_top.v              # Top-level SoC testbench
├── tb_system.v           # System-level testbench
├── tb_gls.v              # Gate-level simulation testbench
├── tb_afe_bridge.v       # AFE bridge unit test
├── tb_nfc_mailbox.v      # NFC mailbox unit test
├── tb_security_engine.v  # Security engine unit test
└── tb_mac_unit.v         # MAC unit test
```

## Quy ước

- Tên file testbench: `tb_<module_name>.v`
- Mỗi testbench tự chứa (self-contained), có thể chạy độc lập
- Sử dụng `$dumpfile` / `$dumpvars` để xuất waveform VCD
- Kết thúc bằng `$finish` với exit code: 0 = PASS, 1 = FAIL
- Log kết quả ra console với format: `[PASS]` hoặc `[FAIL]`

## Chạy testbench

```bash
# Từ thư mục gốc project (chạy RTL top)
make sim TOP=tb_top

# Hoặc chạy unit test riêng biệt
make sim TOP=tb_nfc_mailbox
```
