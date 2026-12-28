// *******************************************************************************************
//
//      Name :      console.h
//      Purpose :   A plain text screen, for Lisp until it has windows.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************

#pragma once

void CONInitialise(void);
void CONWrite(const char *s);                                                       // From the main loop's side
void CONShow(void);                                                                 // All of it again, when the windows have gone
void CONEmpty(void);                                                                // Take what Lisp has printed, without showing it
void CONUpdate(void);                                                               // Show what is new, and take what is typed
void CONTyped(uint8_t c);
