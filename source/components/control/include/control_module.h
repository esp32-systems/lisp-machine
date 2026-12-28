// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      control_module.h
//      Purpose :   Control of the Lisp machine from the PC, over the serial link, interface.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#pragma once

#include "common_module.h"

typedef int (*CTLTYPER)(const uint8_t *text,int count);                             // Types it, or as much as there is room for. How many characters are still to go
void CTLSetTyper(CTLTYPER typer);
void CTLUpdate(void);                                                               // Do any commands that have come.
