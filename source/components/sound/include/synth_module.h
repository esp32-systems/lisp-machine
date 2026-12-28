// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      synth_module.h
//      Purpose :   A synthesiser : 16 voices, and notes that are given in advance.
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#pragma once
#include <stdint.h>
#include <stdbool.h>

#define SYN_VOICES          (16)
#define SYN_WAITING         (512)                                                   // Notes that can be waiting
#define SYN_SOUNDS          (128)                                                   // Waves and recordings, by number

typedef enum { SYN_SINE,SYN_TRIANGLE,SYN_SAWTOOTH,SYN_SQUARE,SYN_NOISE,SYN_FIRST_OWN = 8 } SYNSOUND;

typedef struct {
    uint32_t at;                                                                    // When, in milliseconds : SYNGetTime(). At once if it has gone
    int sound;                                                                      // SYNSOUND, or one that was given
    int frequency;                                                                  // Hundredths of a hertz. For a recording 100 is as it was
    int length;                                                                     // Milliseconds until it is let go. 0 is a recording's own
    int volume,pan;                                                                 // 0-255. pan is 128 in the middle
    int attack,decay,sustain,release;                                               // Milliseconds, but for sustain, which is 0-255
    int cutoff;                                                                     // The filter, in hertz : what is above it is quieter. 0 for none
    int slide;                                                                      // The frequency that it has got to at the end. 0 : it stays
} SYNNOTE;

typedef enum { SYN_OKAY,SYN_FULL,SYN_NO_SOUND } SYNRESULT;

void SYNInitialise(int rate);                                                       // Then SNDSetSource(SYNRender)
void SYNRender(int16_t *stereo,int frames);
SYNRESULT SYNPlay(const SYNNOTE *note);
bool SYNSetSound(int number,const int16_t *data,uint32_t count,uint32_t rate);      // It is copied. rate is 0 for one turn of a wave
void SYNStop(void);                                                                 // Everything, and what is waiting
uint32_t SYNGetTime(void);
int SYNGetWaiting(void);
int SYNGetPlaying(void);
