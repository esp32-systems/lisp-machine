// *******************************************************************************************
//
//      Name :      devices.h
//      Purpose :   What Lisp can do to the machine : %service 26, and (%device operation ...).
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************

#pragma once

void DEVInitialise(void);
void DEVUpdate(void);                                                               // Keys, and the mouse, become events. From the main loop
bool DEVHasWindows(void);                                                           // Lisp draws the display, not console.c
void DEVLispHasEnded(void);                                                         // Give the display back
