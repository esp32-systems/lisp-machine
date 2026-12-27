# *******************************************************************************************
#
#       Name :      Makefile
#       Purpose :   Tests the RISC-V processor with the published tests : make test
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       The tests are https://github.com/riscv-software-src/riscv-tests (BSD), downloaded into
#       build, and not kept here. The board's compiler, which PlatformIO downloads, assembles them.
#
ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))../../../..)
OUT = $(ROOT)/build/test/riscv
COMMIT = d11abcf43810c3f3abcb3e033d4b7de165cd07e7
TESTS = $(ROOT)/build/riscv-tests-$(COMMIT)
CROSS = $(HOME)/.platformio/packages/toolchain-riscv32-esp/bin/riscv32-esp-elf-gcc

.PHONY: test elfs
test: $(OUT)/riscvtest elfs
	$(OUT)/riscvtest $(OUT)/*.elf
	gcc -O2 -shared -fPIC -DRUNTIME -I../include -o $(OUT)/riscv.so ../src/riscv.c -lm
	python3 -B ties.py $(OUT)/riscv.so

$(OUT)/riscvtest: riscvtest.c ../src/riscv.c ../include/riscv_module.h
	mkdir -p $(OUT)
	gcc -O2 -Wall -Werror -Wno-unused-result -DRUNTIME -I../include -o $@ riscvtest.c ../src/riscv.c -lm

$(TESTS)/isa:
	rm -rf $(TESTS) && mkdir -p $(TESTS) && cd $(TESTS) && git init -q && \
	git fetch -q --depth 1 https://github.com/riscv-software-src/riscv-tests.git $(COMMIT) && git checkout -q FETCH_HEAD

elfs: $(TESTS)/isa
	mkdir -p $(OUT)
	for part in ui um ua uf uc; do for t in $(TESTS)/isa/rv32$$part/*.S; do \
		elf=$(OUT)/$$part-$$(basename $$t .S).elf; [ $$elf -nt riscv_test.h ] || echo $$t $$elf; done; done | \
	xargs -r -P 8 -L 1 sh -c '$(CROSS) -march=rv32imafc_zicsr_zifencei -mabi=ilp32f -nostdlib -nostartfiles -static \
		-I. -I$(TESTS)/isa/macros/scalar -Wl,-Ttext=0x48000000,-N,--no-relax,--no-warn-rwx-segments -o $$1 $$0'
