MAKEFILE_DIR := $(shell dirname $(realpath $(firstword $(MAKEFILE_LIST))))

SOURCES = $(MAKEFILE_DIR)/src/*.vhd
TOPLEVEL = PUF_TRNG_LRSS
TOPTESTBENCH = TB_$(TOPLEVEL)
IOTOPLEVEL = chip_top
IOTOPTESTBENCH = TB_$(IOTOPLEVEL)_$(TOPLEVEL)
TESTBENCHPATH = $(MAKEFILE_DIR)/src/Testbenches
MACROPATH = $(MAKEFILE_DIR)/macros
WORKDIR = $(MAKEFILE_DIR)/work
GHDL_FLAGS = --workdir=$(WORKDIR)
GHDL_SIM_FLAGS = --stop-time=130us --ieee-asserts=disable-at-0
PDK_ROOT ?= $(MAKEFILE_DIR)/gf180mcu
PDK ?= gf180mcuD
PDK_COMMIT ?= 354ca965b3ea7bc881dc849e27f00d1e1d7a2376
PRECHECK_ROOT = $(MAKEFILE_DIR)/gf180mcu-precheck
PRECHECK_TAG = 1.8.3
ID = G803PTLC
VERILATOR ?= verilator
YOSYS ?= yosys
VERILATOR_FLAGS = --binary --timing -O3 -j 0 -I$(TESTBENCHPATH) -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-COMBDLY
IO_MODELS = $(WORKDIR)/gf180mcu_fd_io_verilator.v
LIBERTY = $(PDK_ROOT)/$(PDK)/libs.ref/gf180mcu_fd_sc_mcu7t5v0/lib/gf180mcu_fd_sc_mcu7t5v0__tt_025C_5v00.lib
POSTLAYOUT_NETLIST = $(WORKDIR)/$(IOTOPLEVEL)_postlayout_flat.v
SC = gf180mcu_fd_sc_mcu7t5v0
RO_MACROS = ringoscillator_11 ringoscillator_13 ringoscillator_23 ringoscillator_25 ringoscillator_47
CLASSIC_MACROS = $(RO_MACROS) tappeddelaychain
SYM_MACROS = nand_latch nor_latch butterfly_sym tero_cell arbiter4
ALL_MACROS = $(CLASSIC_MACROS) $(SYM_MACROS)
SYMPLUGIN = PYTHONPATH=$(MACROPATH)/symmetry:$$PYTHONPATH
MACRO_MODELS = $(foreach m,$(ALL_MACROS),$(MACROPATH)/$(m)/runs/RUN*/final/vh/$(m).vh)
WS_IP_MODELS = $(MACROPATH)/gf180mcu_ws_ip__logo/vh/gf180mcu_ws_ip__logo.v $(MACROPATH)/gf180mcu_ws_ip__marker/vh/gf180mcu_ws_ip__marker.v $(MACROPATH)/gf180mcu_ws_ip__project_id/vh/gf180mcu_ws_ip__project_id.v $(MACROPATH)/gf180mcu_ws_ip__qrcode_id/vh/gf180mcu_ws_ip__qrcode_id.v $(MACROPATH)/gf180mcu_ws_ip__shuttle_id/vh/gf180mcu_ws_ip__shuttle_id.v

all: clean analyze sim convert remove_empty_modules sim_converted clone_pdk sim_with_io cell_replacement build_macros erase_macro_rtl build_design sim_postlayout waferspace_precheck

.PHONY: all clean analyze sim sim_ciphers convert remove_empty_modules sim_converted clone_pdk io_models sim_with_io cell_replacement build_macros erase_macro_rtl build_design sim_postlayout waferspace_precheck

clean:
	rm -rf $(WORKDIR)
	rm -rf $(PDK_ROOT)
	rm -rf $(PRECHECK_ROOT)
	rm -rf $(MAKEFILE_DIR)/runs
	rm -rf $(MACROPATH)/*/runs
	rm -rf $(MAKEFILE_DIR)/*.v
	ghdl --clean

analyze:
	mkdir -p $(WORKDIR)
	ghdl -a $(GHDL_FLAGS) $(SOURCES)
	ghdl -a $(GHDL_FLAGS) $(TESTBENCHPATH)/sim_models/*.vhd
	ghdl -a $(GHDL_FLAGS) $(TESTBENCHPATH)/$(TOPTESTBENCH).vhd
	ghdl -a $(GHDL_FLAGS) $(TESTBENCHPATH)/TB_lrss_core.vhd
	ghdl -e $(GHDL_FLAGS) $(TOPTESTBENCH)
	ghdl -e $(GHDL_FLAGS) TB_lrss_core

sim:
	ghdl -r $(GHDL_FLAGS) $(TOPTESTBENCH) $(GHDL_SIM_FLAGS)

sim_ciphers:
	for c in 0 1; do for i in 0 1; do for b in 7 13; do for d in 1 2 3 4; do \
		if [ $$i = 1 ] && [ $$d = 1 ]; then continue; fi; \
		if [ $$b = 13 ] && [ $$d = 4 ]; then continue; fi; \
		ghdl -r $(GHDL_FLAGS) TB_lrss_core -gcipher=$$c -gipm=$$i -gbits=$$b -gd=$$d --ieee-asserts=disable-at-0 || exit 1; \
	done; done; done; done

convert:
	mkdir -p $(WORKDIR)/conv
	ghdl -a --workdir=$(WORKDIR)/conv $(SOURCES)
	ghdl synth --latches --out=verilog --workdir=$(WORKDIR)/conv $(TOPLEVEL) > $(TOPLEVEL).v

remove_empty_modules:
	awk 'FNR == NR { \
	         if ($$1 == "module") { m = $$2; sub(/\(.*/, "", m); h = 1 } \
	         if (h && /\);[ \t]*$$/) { h = 0; e = 1; next } \
	         if (e && NF) { if ($$1 == "endmodule") empty[m] = 1; e = 0 } \
	         next } \
	     skip { if (/\);/) skip = 0; next } \
	     $$1 == "module" { m = $$2; sub(/\(.*/, "", m); if (m in empty) del = 1 } \
	     del { if ($$1 == "endmodule") del = 0; next } \
	     ($$1 in empty) { if (!/\);/) skip = 1; next } \
	     { print }' $(TOPLEVEL).v $(TOPLEVEL).v > $(TOPLEVEL).v.tmp
	mv $(TOPLEVEL).v.tmp $(TOPLEVEL).v

sim_converted:
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_converted --top-module $(TOPTESTBENCH)_verilog $(TESTBENCHPATH)/$(TOPTESTBENCH)_verilog.v $(TOPLEVEL).v
	$(WORKDIR)/obj_sim_converted/V$(TOPTESTBENCH)_verilog

clone_pdk:
	rm -rf $(MAKEFILE_DIR)/gf180mcu
	ciel enable $(PDK_COMMIT) --pdk-root $(PDK_ROOT) --pdk-family $(PDK) --include-libraries all

io_models:
	mkdir -p $(WORKDIR)
	sed '/rnmos/d' $(PDK_ROOT)/$(PDK)/libs.ref/gf180mcu_fd_io/verilog/gf180mcu_fd_io.v > $(IO_MODELS)

sim_with_io: io_models
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_with_io --top-module $(IOTOPTESTBENCH) $(TESTBENCHPATH)/$(IOTOPTESTBENCH).v $(IO_MODELS) $(WS_IP_MODELS) ${TOPLEVEL}.v ${IOTOPLEVEL}.sv
	$(WORKDIR)/obj_sim_with_io/V$(IOTOPTESTBENCH)

cell_replacement:
	sed -i '/^module inv\b/,/^endmodule/d' $(TOPLEVEL).v
	sed -i '/^module nand2\b/,/^endmodule/d' $(TOPLEVEL).v
	sed -i '/^module nor2\b/,/^endmodule/d' $(TOPLEVEL).v
	sed -i '/^module mux2\b/,/^endmodule/d' $(TOPLEVEL).v
	sed -i '/^module buff\b/,/^endmodule/d' $(TOPLEVEL).v
	sed -i '/^module latch\b/,/^endmodule/d' $(TOPLEVEL).v
	sed -i 's/  inv /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__inv_1 /g' $(TOPLEVEL).v
	sed -i 's/  nand2 /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 /g' $(TOPLEVEL).v
	sed -i 's/  nor2 /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nor2_1 /g' $(TOPLEVEL).v
	sed -i 's/  mux2 /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__mux2_2 /g' $(TOPLEVEL).v
	sed -i 's/  buff /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__buf_1 /g' $(TOPLEVEL).v
	sed -i 's/  latch /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__latrsnq_1 /g' $(TOPLEVEL).v
	sed -i '/gf180mcu_fd_sc_mcu7t5v0__/,/);/{s/\.i(/\.I(/;s/\.zn(/\.ZN(/;s/\.i0(/\.I0(/;s/\.i1(/\.I1(/;s/\.s(/\.S(/;s/\.z(/\.Z(/;s/\.a1(/\.A1(/;s/\.a2(/\.A2(/}' $(TOPLEVEL).v
	sed -i '/gf180mcu_fd_sc_mcu7t5v0__/,/);/{s/\.lat_e(/\.E(/;s/\.lat_setn(/\.SETN(/;s/\.lat_rn(/\.RN(/;s/\.lat_d(/\.D(/;s/\.lat_q(/\.Q(/}' $(TOPLEVEL).v
	sed -i 's/(input/(\n   `ifdef USE_POWER_PINS\n   inout wire VSS,\n   inout wire VDD,\n   `endif\n   input/g' $(TOPLEVEL).v
	sed -z -i 's/(\n    \./(\n    `ifdef USE_POWER_PINS\n    \.VSS(VSS),\n    \.VDD(VDD),\n    `endif\n    \./g' $(TOPLEVEL).v

build_macros:
	for m in $(CLASSIC_MACROS); do librelane $(MACROPATH)/$$m/$$m.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk || exit 1; done
	for m in $(SYM_MACROS); do $(SYMPLUGIN) librelane $(MACROPATH)/$$m/$$m.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk || exit 1; done

erase_macro_rtl:
	for m in $(ALL_MACROS); do sed -i "/^module $$m\b/,/^endmodule/d" $(TOPLEVEL).v; done

build_design:
	librelane $(IOTOPLEVEL).yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk

sim_postlayout: io_models
	$(YOSYS) -q -p "read_liberty -overwrite -ignore_miss_func $(LIBERTY); read_verilog $(wildcard $(MAKEFILE_DIR)/runs/RUN*/final/nl/$(IOTOPLEVEL).nl.v); hierarchy -top $(IOTOPLEVEL); flatten; opt_clean -purge; splitnets; opt_clean -purge; write_verilog -noattr $(POSTLAYOUT_NETLIST)"
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_postlayout --top-module $(IOTOPTESTBENCH) $(IO_MODELS) $(WS_IP_MODELS) $(MACRO_MODELS) $(POSTLAYOUT_NETLIST) $(TESTBENCHPATH)/$(IOTOPTESTBENCH).v
	$(WORKDIR)/obj_sim_postlayout/V$(IOTOPTESTBENCH)

waferspace_precheck:
	git clone https://github.com/wafer-space/gf180mcu-precheck --branch $(PRECHECK_TAG) $(PRECHECK_ROOT)
	mkdir -p $(WORKDIR)/precheck
	PDK_ROOT=$(PDK_ROOT) PDK=$(PDK) python3 $(PRECHECK_ROOT)/precheck.py --input $(MAKEFILE_DIR)/runs/RUN*/final/gds/$(IOTOPLEVEL).gds --top $(IOTOPLEVEL) --id $(ID) --cob --dir $(WORKDIR)/precheck 
