#
#       The synthesiser's test, on the PC : make -C source/components/sound/test
#
OUT = ../../../../build/test
test:
	mkdir -p $(OUT)
	gcc -O2 -Wall -Wextra -DRUNTIME -I../include -I../../common/include -o $(OUT)/synthtest main.c ../src/synth.c -lm -lpthread
	$(OUT)/synthtest
.PHONY: test
