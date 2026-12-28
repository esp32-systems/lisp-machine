// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      uext.c
//      Purpose :   The PC has no UEXT connector, only the serial port of one, which is a TCP port (-uart).
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#include "common_module.h"
#include "uext_module.h"

UEXRESULT UEXSerial(int baud,int bits,int parity) { COMUartSetup(baud,bits,parity);return UEX_OKAY; }
UEXRESULT UEXI2C(int address,const uint8_t *out,int outCount,uint8_t *in,int inCount) { return UEX_NOT_HERE; }
UEXRESULT UEXSPI(int hertz,int mode,uint8_t *data,int count) { return UEX_NOT_HERE; }
UEXRESULT UEXPin(int pin,UEXPIN what,int *level) { return UEX_NOT_HERE; }
