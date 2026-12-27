include ../environment/system.make
APPNAME = lispm
RUNDEPS = world
include $(BUILDENVDIR)board.make

.PHONY: world
world:
	$(MAKE) -C ../lisp world
compile upload: world
