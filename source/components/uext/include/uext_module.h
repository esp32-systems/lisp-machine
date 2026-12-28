// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      uext_module.h
//      Purpose :   The UEXT connector : I2C, SPI, and pins of its own. (Its serial port is COMUart.)
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#pragma once
#include <stdint.h>
#include <stdbool.h>

typedef enum { UEX_NO_ANSWER,UEX_OKAY,UEX_IN_USE,UEX_NOT_HERE,UEX_WRONG } UEXRESULT;    // Lisp has these numbers too (uext.lisp)
typedef enum { UEX_READ,UEX_READ_PULLED_UP,UEX_LOW,UEX_HIGH } UEXPIN;

#define UEX_MOST            (4096)                                                  // Bytes at once

UEXRESULT UEXSerial(int baud,int bits,int parity);
UEXRESULT UEXI2C(int address,const uint8_t *out,int outCount,uint8_t *in,int inCount);  // Both 0 : is anything there ?
UEXRESULT UEXSPI(int hertz,int mode,uint8_t *data,int count);                       // What comes back replaces what was sent
UEXRESULT UEXPin(int pin,UEXPIN what,int *level);                                   // pin is the connector's number, 3-10
