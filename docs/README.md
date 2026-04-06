# Documentation

Thư mục chứa tài liệu thiết kế cho Smart BMS IC.

## Cấu trúc

```
docs/
├── architecture.md       # Kiến trúc tổng thể SoC
├── module_spec/          # Đặc tả từng module
│   ├── bms_controller.md
│   ├── adc_interface.md
│   ├── cell_balancer.md
│   └── protection_logic.md
├── register_map.md       # Bảng register map chi tiết
├── design_review/        # Tài liệu design review
└── images/               # Sơ đồ khối, diagrams
```

## Tài liệu cần có

1. **Architecture Document** — Sơ đồ khối, data flow, bus topology
2. **Module Specification** — Interface, timing diagram, FSM cho từng module
3. **Register Map** — Địa chỉ, bit field, reset value, access type (R/W/RO)
4. **Verification Plan** — Test plan, coverage targets, regression checklist
5. **Integration Guide** — Hướng dẫn tích hợp firmware + RTL

## Format

- Tài liệu viết bằng Markdown
- Sơ đồ vẽ bằng draw.io hoặc Mermaid
- Bảng register dùng format Markdown table
