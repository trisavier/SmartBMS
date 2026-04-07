###############################################################################
# Smart BMS IC - Top-Level Makefile
# Target: PicoRV32 RISC-V SoC for Battery Management
# Toolchain: Icarus Verilog (iverilog/vvp)
###############################################################################

# ── Tool Configuration ──────────────────────────────────────────────────────
IVERILOG    := iverilog
VVP         := vvp
VERILATOR   := verilator

# ── Directory Layout ────────────────────────────────────────────────────────
RTL_DIR     := rtl
TB_DIR      := tb
SIM_DIR     := sim
FW_DIR      := firmware
BUILD_DIR   := $(SIM_DIR)/build
WAVE_DIR    := $(SIM_DIR)/waves
LOG_DIR     := $(SIM_DIR)/logs

# ── Source Files ────────────────────────────────────────────────────────────
RTL_SRCS    := $(wildcard $(RTL_DIR)/*.v)
TB_SRCS     := $(wildcard $(TB_DIR)/*.v)

# ── Simulation Target ──────────────────────────────────────────────────────
# Usage: make sim TOP=tb_picorv32_top
TOP         ?= tb_picorv32_top
SIM_BIN     := $(BUILD_DIR)/$(TOP).vvp
VCD_FILE    := $(WAVE_DIR)/$(TOP).vcd
LOG_FILE    := $(LOG_DIR)/$(TOP).log

# ── Compiler Flags ──────────────────────────────────────────────────────────
IVFLAGS     := -g2005-sv
IVFLAGS     += -I$(RTL_DIR)
IVFLAGS     += -I$(TB_DIR)
IVFLAGS     += -DSIMULATION
IVFLAGS     += -Wall

VVPFLAGS    := -lxt2

# ── Verilator Lint Flags ───────────────────────────────────────────────────
LINT_FLAGS  := --lint-only
LINT_FLAGS  += -Wall
LINT_FLAGS  += --top-module picorv32
LINT_FLAGS  += -I$(RTL_DIR)

###############################################################################
# Targets
###############################################################################

.PHONY: all sim lint clean help dirs system_sim

## Default target
all: sim

## Create output directories
dirs:
	@mkdir -p $(BUILD_DIR) $(WAVE_DIR) $(LOG_DIR)

## ─── Simulation ────────────────────────────────────────────────────────────
## Compile and run simulation
## Usage: make sim TOP=<testbench_module_name>
sim: dirs
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [COMPILE] $(TOP)"
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(IVERILOG) $(IVFLAGS) -o $(SIM_BIN) \
		$(TB_DIR)/$(TOP).v \
		$(RTL_SRCS)
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [SIMULATE] $(TOP)"
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(VVP) $(SIM_BIN) $(VVPFLAGS) | tee $(LOG_FILE)
	@echo ""
	@echo "  Waveform: $(VCD_FILE)"
	@echo "  Log:      $(LOG_FILE)"
	@echo ""

## ─── Lint ──────────────────────────────────────────────────────────────────
## Run Verilator lint check on RTL sources
lint:
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [LINT] Running Verilator lint..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(VERILATOR) $(LINT_FLAGS) $(RTL_SRCS)
	@echo "  [LINT] PASSED ✓"

## ─── Clean ─────────────────────────────────────────────────────────────────
## Remove all generated files
clean:
	@echo "  [CLEAN] Removing build artifacts..."
	rm -rf $(BUILD_DIR)/*.vvp
	rm -rf $(WAVE_DIR)/*.vcd $(WAVE_DIR)/*.lxt
	rm -rf $(LOG_DIR)/*.log
	@echo "  [CLEAN] Done ✓"

## ─── System Integration Simulation ───────────────────────────────────────
## Build firmware, convert hex, compile SoC + TB, run end-to-end sim
system_sim: dirs fw
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [SYSTEM] Converting firmware hex..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	python3 $(FW_DIR)/hex_to_mem.py $(FW_DIR)/bms_fw.hex $(FW_DIR)/firmware.hex
	cp $(FW_DIR)/firmware.hex firmware.hex
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [SYSTEM] Compiling full SoC testbench..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(IVERILOG) $(IVFLAGS) -o $(BUILD_DIR)/tb_system.vvp \
		$(TB_DIR)/tb_system.v \
		$(RTL_SRCS)
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [SYSTEM] Running system simulation..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(VVP) $(BUILD_DIR)/tb_system.vvp | tee $(LOG_DIR)/tb_system.log

## ─── Gate-Level Synthesis & Simulation ───────────────────────────────────
synth: dirs
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [SYNTH] Running Yosys Generic Synthesis..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	yosys syn/synth.ys

gls: dirs fw synth
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [GLS] Converting firmware hex..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	python3 $(FW_DIR)/hex_to_mem.py $(FW_DIR)/bms_fw.hex $(FW_DIR)/firmware.hex
	cp $(FW_DIR)/firmware.hex firmware.hex
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [GLS] Compiling Gate-Level Testbench..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(IVERILOG) $(IVFLAGS) -o $(BUILD_DIR)/tb_gls.vvp \
		$(TB_DIR)/tb_gls.v \
		$(BUILD_DIR)/top_netlist.v \
		$(RTL_DIR)/sram.v \
		/usr/share/yosys/simlib.v
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [GLS] Running Gate-Level Simulation (Zero-Delay)..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(VVP) $(BUILD_DIR)/tb_gls.vvp | tee $(LOG_DIR)/tb_gls.log


## ─── Help ──────────────────────────────────────────────────────────────────
## Display available targets
help:
	@echo ""
	@echo "  Smart BMS IC — Makefile Targets"
	@echo "  ════════════════════════════════════════════════════════"
	@echo ""
	@echo "  make sim   [TOP=<tb>]  — Compile & run simulation"
	@echo "  make lint              — Run Verilator lint on RTL"
	@echo "  make fw                — Build firmware (.elf + .hex)"
	@echo "  make clean             — Remove generated files"
	@echo "  make help              — Show this help message"
	@echo ""
	@echo "  Example:"
	@echo "    make sim TOP=tb_picorv32_top"
	@echo "    make fw"
	@echo ""

## ─── Firmware Build ───────────────────────────────────────────────────────
## Cross-compile C firmware for PicoRV32 (RV32IM, bare-metal)
## Produces: firmware/bms_fw.elf and firmware/bms_fw.hex

# Toolchain — riscv64-unknown-elf can target rv32 with -march=rv32im
RISCV_CC     := riscv64-unknown-elf-gcc
RISCV_OBJCOPY:= riscv64-unknown-elf-objcopy
RISCV_OBJDUMP:= riscv64-unknown-elf-objdump
RISCV_SIZE   := riscv64-unknown-elf-size

# Compiler flags for PicoRV32 bare-metal
CFLAGS       := -march=rv32im -mabi=ilp32
CFLAGS       += -O1 -g
CFLAGS       += -nostdlib -nostartfiles -ffreestanding
CFLAGS       += -Wall -Wextra -Wno-unused-parameter
CFLAGS       += -I$(FW_DIR)

# Linker script
LDSCRIPT     := $(FW_DIR)/bms.ld
LDFLAGS      := -T$(LDSCRIPT) -Wl,--gc-sections -Wl,-Map=$(FW_DIR)/bms_fw.map

# Firmware source files
FW_ASM       := $(FW_DIR)/startup.s
FW_C_SRCS    := $(FW_DIR)/main.c     \
                $(FW_DIR)/afe.c       \
                $(FW_DIR)/security.c  \
                $(FW_DIR)/nfc.c       \
                $(FW_DIR)/mac.c       \
                $(FW_DIR)/bms_logic.c

FW_ELF       := $(FW_DIR)/bms_fw.elf
FW_HEX       := $(FW_DIR)/bms_fw.hex
FW_BIN       := $(FW_DIR)/bms_fw.bin

.PHONY: fw fw-clean fw-size

fw: $(FW_ELF) $(FW_HEX)
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [FW] Firmware build complete"
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@$(RISCV_SIZE) $(FW_ELF)
	@echo ""
	@echo "  ELF:  $(FW_ELF)"
	@echo "  HEX:  $(FW_HEX)"
	@echo "  MAP:  $(FW_DIR)/bms_fw.map"
	@echo ""

$(FW_ELF): $(FW_ASM) $(FW_C_SRCS) $(LDSCRIPT)
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  [FW] Compiling firmware..."
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	$(RISCV_CC) $(CFLAGS) $(LDFLAGS) -o $@ $(FW_ASM) $(FW_C_SRCS)

$(FW_HEX): $(FW_ELF)
	@echo "  [FW] Generating HEX..."
	$(RISCV_OBJCOPY) -O verilog $< $@
	@echo "  [FW] Generating BIN..."
	$(RISCV_OBJCOPY) -O binary $< $(FW_BIN)
	@echo "  [FW] Disassembly..."
	$(RISCV_OBJDUMP) -d -S $< > $(FW_DIR)/bms_fw.dis

fw-size: $(FW_ELF)
	@$(RISCV_SIZE) -A $<

fw-clean:
	rm -f $(FW_DIR)/bms_fw.elf $(FW_DIR)/bms_fw.hex $(FW_DIR)/bms_fw.bin
	rm -f $(FW_DIR)/bms_fw.map $(FW_DIR)/bms_fw.dis
