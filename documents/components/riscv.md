# The RISC-V processor

`source/components/riscv`. It is only used on the PC, to run the code that the board runs itself.

- **RV32IMAFC**, which is what the board's cores have, but for Espressif's own additions.
- A 16 bit instruction is looked up in a table, which says what 32 bit one it stands for.
- **Memory is up to four blocks** (`RVAddMemory()`), at the addresses that the board has them. Anything else stops it, and says where.
- **Compiled code calls C by jumping below `RV_KERNEL_TOP`.** That stops it, and whoever is running it does what was asked.
- It does nearly 200 million simple instructions a second.
- `make -C source/components/riscv/test test` runs the published tests, and checks the rounding that the PC hasn't got (ties away from 0) against exact fractions.
