# The kernel

`source/components/kernel`. What compiled Lisp stands on, in C : memory, the collector, `catch` and `throw`, special variables' bindings, big numbers, and loading a world. `development/design.md` says how it all fits.

- `KERInitialise()`, `KERLoadWorld(name)`, `KERRun()`. It runs until Lisp calls `(%exit n)`.
- Compiled code calls it through a table in the thread. The order of `kernel[]` in `kernel.c` and of the list in `compiler/generate.lisp` must be the same.
- `(%service n a b c)` is for everything that needn't be quick. `_KService()` has the numbers.
- An error prints what and where, and ends the program, until there is a debugger.
- `KERCollectAlways(true)` collects whenever anything is made, which finds pointers that the collector wasn't told about.
