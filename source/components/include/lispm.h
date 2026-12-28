// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      lispm.h
//      Purpose :   Single include file for the shared parts
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#pragma once

#include "common_module.h"                                                          // Hardware & logging
#include "display_module.h"                                                         // HDMI display
#include "blitter_module.h"                                                         // Drawing on it
#include "usb_module.h"                                                             // USB devices
#include "keyboard_module.h"                                                        // Keyboard
#include "hid_module.h"                                                             // Mouse and gamepad
#include "sound_module.h"                                                           // Sound output
#include "uext_module.h"                                                            // The UEXT connector
#include "storage_module.h"                                                         // Files : SD card or USB key
#include "network_module.h"                                                         // Ethernet
#include "control_module.h"                                                         // control.py
