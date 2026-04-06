# Testbench Files

Thư mục chứa các testbench để verify từng module và toàn bộ hệ thống Smart BMS IC.

## Cấu trúc

```
tb/
├── tb_picorv32_top.v     # Top-level SoC testbench
├── tb_bms_controller.v   # BMS controller unit test
├── tb_adc_interface.v    # ADC interface unit test
├── tb_cell_balancer.v    # Cell balancer unit test
├── tb_protection_logic.v # Protection logic unit test
├── tb_i2c_master.v       # I2C master unit test
└── include/
    ├── bms_tasks.vh      # Shared testbench tasks
    └── test_params.vh    # Common test parameters
```

## Quy ước

- Tên file testbench: `tb_<module_name>.v`
- Mỗi testbench tự chứa (self-contained), có thể chạy độc lập
- Sử dụng `$dumpfile` / `$dumpvars` để xuất waveform VCD
- Kết thúc bằng `$finish` với exit code: 0 = PASS, 1 = FAIL
- Log kết quả ra console với format: `[PASS]` hoặc `[FAIL]`

## Chạy testbench

```bash
# Từ thư mục gốc project
make sim TOP=tb_picorv32_top
```
