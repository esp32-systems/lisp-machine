// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      riscvtest.c
//      Purpose :   Runs the published RISC-V tests, each an ELF file, and then times the processor.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <elf.h>
#include <time.h>
#include "riscv_module.h"

#define BASE                (0x48000000)
#define SIZE                (1024 * 1024)

static uint8_t block[SIZE + RV_SPARE];
static const char *whys[] = { "never ended","called the kernel","ecall","ebreak","illegal instruction","bad address" };

static bool _Run(const char *name) {
    static uint8_t file[SIZE];
    FILE *f = fopen(name,"rb");
    if (f == NULL) return false;
    fread(file,1,SIZE,f);fclose(f);
    const Elf32_Ehdr *e = (const Elf32_Ehdr *)file;
    const Elf32_Phdr *p = (const Elf32_Phdr *)(file + e->e_phoff);
    memset(block,0,sizeof(block));
    for (int i = 0;i < e->e_phnum;i++) if (p[i].p_type == PT_LOAD) memcpy(block + p[i].p_vaddr - BASE,file + p[i].p_offset,p[i].p_filesz);
    RISCV r;
    RVReset(&r);
    r.pc = e->e_entry;
    const RVSTOP why = RVRun(&r,1000000);
    if (why == RV_ECALL && r.x[10] == 0) return true;
    printf("%s : %s at %08X, test %d, bad address %08X\n",name,whys[why],r.pc,r.x[why == RV_ECALL ? 10 : 3],r.badAddress);
    return false;
}

/**
 * @brief      Add up to 100 million, to see how fast it is.
 */
static void _Speed(void) {
    static const uint32_t code[] = { 0x00B50533,0xFFF58593,0xFE059CE3,0x00000073 };
    RISCV r;
    memcpy(block,code,sizeof(code));
    RVReset(&r);
    r.pc = BASE;r.x[11] = 100000000;
    const clock_t from = clock();
    RVRun(&r,UINT64_MAX);
    printf("%.0f million instructions a second\n",r.count / 1e6 / ((double)(clock() - from) / CLOCKS_PER_SEC));
}

int main(int argc,char *argv[]) {
    int passed = 0;
    RVAddMemory(BASE,SIZE,block);
    for (int i = 1;i < argc;i++) passed += _Run(argv[i]);
    printf("%d of %d passed\n",passed,argc - 1);
    _Speed();
    return passed == argc - 1 && passed != 0 ? 0 : 1;
}
