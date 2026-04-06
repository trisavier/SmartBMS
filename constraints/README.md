# Constraints

Thư mục chứa các file ràng buộc thiết kế (design constraints).

## Cấu trúc

```
constraints/
├── timing.sdc            # Synopsys Design Constraints (timing)
├── pin_assignment.pcf    # Pin constraints (nếu dùng FPGA prototype)
└── lint_waiver.cfg       # Verilator lint waiver rules
```

## Mô tả

| File              | Mục đích                                      |
|-------------------|-----------------------------------------------|
| `timing.sdc`      | Clock definition, input/output delay, false paths |
| `pin_assignment.pcf` | Pin mapping cho FPGA prototyping (tùy chọn)  |
| `lint_waiver.cfg` | Suppress các lint warning đã review           |

## Clock Specification

- **System Clock**: 50 MHz (20ns period) — target cho BMS IC
- **Slow Clock**: 1 MHz (1000ns) — cho ADC sampling

## Lưu ý

- SDC tuân theo chuẩn Synopsys Design Constraints
- Mọi waiver phải có comment giải thích lý do
