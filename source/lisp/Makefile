# *******************************************************************************************
#
#       Name :      Makefile
#       Purpose :   Tests Lisp on the PC, from the bottom up : make -j4 test
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))../..)
OUT = $(ROOT)/build/test
C = $(ROOT)/source/components
LISP = python3 -B ../bootstrap/lisp.py
COMPILER = $(addprefix compiler/,assembler.lisp analyse.lisp generate.lisp primitives.lisp world.lisp)

.PHONY: test language analyse assembler branches first
test: language analyse assembler branches first

language:
	$(LISP) base/macros.lisp tests/base.lisp
analyse:
	$(LISP) base/macros.lisp tests/base.lisp compiler/assembler.lisp compiler/analyse.lisp tests/analyse.lisp
assembler:
	python3 -B tests/assembler.py $(SEED)
branches:
	python3 -B tests/assembler.py $(or $(SEED),1) branches

$(OUT)/kerneltest: $(C)/kernel/test/kerneltest.c $(wildcard $(C)/kernel/*/kernel* $(C)/riscv/src/riscv.c $(C)/riscv/include/*)
	mkdir -p $(OUT)
	gcc -g -O2 -Wall -Werror -DRUNTIME -I$(C)/riscv/include -I$(C)/kernel/include -o $@ $(C)/kernel/test/kerneltest.c $(C)/kernel/src/kernel.c $(C)/riscv/src/riscv.c -lm

$(OUT)/first.world: base/macros.lisp $(COMPILER) tests/first.lisp ../bootstrap/lisp.py
	mkdir -p $(OUT)
	echo '(make-world (list "tests/first.lisp") "$@")' > $(OUT)/first-make.lisp
	$(LISP) base/macros.lisp $(COMPILER) $(OUT)/first-make.lisp

# Compiled code, and again with the collector run at every chance
first: $(OUT)/kerneltest $(OUT)/first.world
	$(OUT)/kerneltest $(OUT)/first.world
	$(OUT)/kerneltest $(OUT)/first.world always
