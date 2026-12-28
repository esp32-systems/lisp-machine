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

RUNTIME = base/macros.lisp $(addprefix runtime/,numbers.lisp data.lisp text.lisp structures.lisp)
EVERYTHING = $(RUNTIME) $(COMPILER) runtime/evaluate.lisp

.PHONY: world streams threads objects comments documents test language analyse assembler branches first runtime self listener library
test: language analyse assembler branches first runtime self listener library documents comments objects threads streams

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
	gcc -g -O2 -Wall -Werror -DRUNTIME -I$(C)/riscv/include -I$(C)/kernel/include -I$(C)/common/include -o $@ $(C)/kernel/test/kerneltest.c $(C)/kernel/src/kernel.c $(C)/riscv/src/riscv.c -lm

$(OUT)/first.world: base/macros.lisp $(COMPILER) tests/first.lisp ../bootstrap/lisp.py
	mkdir -p $(OUT)
	echo '(make-world (list "tests/first.lisp") "$@")' > $(OUT)/first-make.lisp
	$(LISP) base/macros.lisp $(COMPILER) $(OUT)/first-make.lisp

# Compiled code, and again with the collector run at every chance
first: $(OUT)/kerneltest $(OUT)/first.world
	$(OUT)/kerneltest $(OUT)/first.world
	$(OUT)/kerneltest $(OUT)/first.world always

# The runtime, compiled
$(OUT)/runtime.world: $(RUNTIME) $(COMPILER) tests/base.lisp tests/runtime.lisp ../bootstrap/lisp.py
	mkdir -p $(OUT)
	echo '(make-world (quote ($(foreach f,$(RUNTIME) tests/base.lisp tests/runtime.lisp,"$(f)"))) "$@")' > $(OUT)/runtime-make.lisp
	$(LISP) base/macros.lisp $(COMPILER) $(OUT)/runtime-make.lisp

runtime: $(OUT)/kerneltest $(OUT)/runtime.world
	$(OUT)/kerneltest $(OUT)/runtime.world
	$(OUT)/kerneltest $(OUT)/runtime.world always

# The compiler, compiled by the bootstrap, compiles itself. The two worlds have to be the same.
$(OUT)/self.world: $(EVERYTHING) tests/self.lisp ../bootstrap/lisp.py
	mkdir -p $(OUT)
	echo '(defvar *own-files* (quote ($(foreach f,$(EVERYTHING),"$(f)") "$(OUT)/files.lisp" "tests/self.lisp")))' > $(OUT)/files.lisp
	echo '(make-world *own-files* "$@")' > $(OUT)/self-make.lisp
	$(LISP) base/macros.lisp $(COMPILER) $(OUT)/files.lisp $(OUT)/self-make.lisp

self: $(OUT)/kerneltest $(OUT)/self.world
	rm -f $(OUT)/second.world
	$(OUT)/kerneltest $(OUT)/self.world
	cmp $(OUT)/self.world $(OUT)/second.world && echo "The two worlds are the same"

# Forms typed to a running world, which compiles them. What comes back is kept in listener.good.
$(OUT)/listener.world: $(EVERYTHING) tests/listener.lisp ../bootstrap/lisp.py
	mkdir -p $(OUT)
	echo '(make-world (quote ($(foreach f,$(EVERYTHING) tests/listener.lisp,"$(f)"))) "$@")' > $(OUT)/listener-make.lisp
	$(LISP) base/macros.lisp $(COMPILER) $(OUT)/listener-make.lisp

listener: $(OUT)/kerneltest $(OUT)/listener.world
	$(OUT)/kerneltest $(OUT)/listener.world < tests/listener.txt > $(OUT)/listener.out
	diff tests/listener.good $(OUT)/listener.out && echo "The listener's answers are right"

# The library is loaded by a running world, and so are its tests
library: $(OUT)/kerneltest $(OUT)/listener.world
	(cat tests/library.txt) | $(OUT)/kerneltest $(OUT)/listener.world | tee $(OUT)/library.out
	grep -q " tests in all, 0 wrong" $(OUT)/library.out

# The world that lispm starts with
world: $(ROOT)/build/lispm.world
$(ROOT)/build/lispm.world: $(EVERYTHING) runtime/library.lisp runtime/packages.lisp runtime/objects.lisp runtime/threads.lisp runtime/streams.lisp runtime/describe.lisp runtime/listener.lisp runtime/graphics.lisp runtime/windows.lisp runtime/textwindows.lisp runtime/listwindows.lisp runtime/editor.lisp runtime/internet.lisp runtime/music.lisp runtime/uext.lisp runtime/settings.lisp runtime/system.lisp ../bootstrap/lisp.py ../scripts/privatenames.py ../scripts/languagedoc.py
	mkdir -p $(OUT)
	python3 ../scripts/privatenames.py > $(OUT)/private.lisp
	python3 ../scripts/languagedoc.py lisp > $(OUT)/documentation.lisp
	echo '(make-world (quote ($(foreach f,$(EVERYTHING) runtime/library.lisp runtime/packages.lisp runtime/objects.lisp runtime/threads.lisp runtime/streams.lisp runtime/describe.lisp runtime/listener.lisp runtime/graphics.lisp runtime/windows.lisp runtime/textwindows.lisp runtime/listwindows.lisp runtime/editor.lisp runtime/internet.lisp runtime/music.lisp runtime/uext.lisp runtime/settings.lisp runtime/system.lisp $(OUT)/documentation.lisp $(OUT)/private.lisp,"$(f)"))) "$@")' > $(OUT)/lispm-make.lisp
	$(LISP) base/macros.lisp $(COMPILER) $(OUT)/lispm-make.lisp

# Every example in the documents
DOCUMENTS = tutorial compatibility api
documents: $(DOCUMENTS:%=document-%)
document-%: $(OUT)/kerneltest $(ROOT)/build/lispm.world
	python3 ../scripts/doctest.py $^ $(ROOT)/documents/$*.md

# That every definition has a comment, and that the list made from them is up to date
comments:
	python3 ../scripts/languagedoc.py check

# Classes and methods : what is typed, and what comes back
objects: $(OUT)/kerneltest $(ROOT)/build/lispm.world
	$(OUT)/kerneltest $(ROOT)/build/lispm.world < tests/objects.txt | tail -n +3 > $(OUT)/objects.out
	diff tests/objects.good $(OUT)/objects.out && echo "Objects are right"

# Threads, and some of them again with the collector run at every chance
threads: $(OUT)/kerneltest $(ROOT)/build/lispm.world
	$(OUT)/kerneltest $(ROOT)/build/lispm.world < tests/threads.txt | tail -n +3 > $(OUT)/threads.out
	diff tests/threads.good $(OUT)/threads.out
	$(OUT)/kerneltest $(ROOT)/build/lispm.world always < tests/threads-short.txt | tail -n +3 > $(OUT)/threads-short.out
	diff tests/threads-short.good $(OUT)/threads-short.out && echo "Threads are right"

# Streams and files, with a storage that is new each time
streams: $(OUT)/kerneltest $(ROOT)/build/lispm.world
	rm -rf $(OUT)/storage && mkdir -p $(OUT)/storage
	STORAGE=$(OUT)/storage $(OUT)/kerneltest $(ROOT)/build/lispm.world < tests/streams.txt | tail -n +3 > $(OUT)/streams.out
	diff tests/streams.good $(OUT)/streams.out && echo "Streams are right"
