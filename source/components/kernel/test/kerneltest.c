// *******************************************************************************************
//
//      Name :      kerneltest.c
//      Purpose :   Runs a world with nothing round it : kerneltest <world> [always]
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************

#include <stdio.h>
#include <stdlib.h>
#include "kernel_module.h"

int main(int argc,char *argv[]) {
    KERCollectAlways(argc > 2);                                                     // Collect at every chance
    if (getenv("STORAGE") != NULL) KERSetStorage(getenv("STORAGE"));                // Where files whose names start with / are
    if (argc < 2 || !KERInitialise() || !KERLoadWorld(argv[1])) { printf("That world can't be loaded\n");return 1; }
    return KERRun();
}
