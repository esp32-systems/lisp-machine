// *******************************************************************************************
//
//      Name :      main.c
//      Purpose :   Test the synthesiser : what it plays is measured.
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "synth_module.h"

#define RATE        (48000)
#define BLOCK       (256)

static int16_t sound[RATE * 4 * 2];                                                 // 4 seconds
static int tests = 0,wrong = 0;

static void _Check(const char *what,double got,double low,double high) {
    tests++;
    if (got >= low && got <= high) return;
    wrong++;printf("Wrong : %s is %g, and should be %g to %g\n",what,got,low,high);
}

static void _Play(double seconds) {
    const int frames = (int)(seconds * RATE) / BLOCK * BLOCK;
    for (int i = 0;i < frames;i += BLOCK) SYNRender(sound + i * 2,BLOCK);
}

static double _Pitch(double from,double to) {                                       // Hz, from where it goes up through 0
    double first = -1,last = 0;
    int n = 0;
    for (int i = (int)(from * RATE);i < (int)(to * RATE);i++) {
        const int a = sound[i * 2],b = sound[i * 2 + 2];
        if (a < 0 && b >= 0) { last = i + (double)-a / (b - a);if (first < 0) first = last; else n++; }
    }
    return (n == 0) ? 0 : n * RATE / (last - first);
}

static double _Loud(double from,double to,int side) {                               // The most
    int most = 0;
    for (int i = (int)(from * RATE);i < (int)(to * RATE);i++) if (abs(sound[i * 2 + side]) > most) most = abs(sound[i * 2 + side]);
    return most;
}

static double _Part(double hz,double from,double to) {                              // How much there is of one frequency
    double a = 0,b = 0;
    const int first = (int)(from * RATE),last = (int)(to * RATE);
    for (int i = first;i < last;i++) { a += sound[i * 2] * cos(2 * M_PI * hz * i / RATE);b += sound[i * 2] * sin(2 * M_PI * hz * i / RATE); }
    return 2 * sqrt(a * a + b * b) / (last - first);
}

int main(void) {
    SYNInitialise(RATE);
    const SYNNOTE plain = { .sound = SYN_SINE,.frequency = 44000,.length = 500,.volume = 255,.pan = 128,.attack = 1,.sustain = 255,.release = 10 };
    static const char *names[] = { "sine","triangle","sawtooth","square" };
    for (int i = SYN_SINE;i <= SYN_SQUARE;i++) for (int hz = 55;hz <= 3520;hz *= 4) {
        SYNNOTE n = plain;
        n.sound = i;n.frequency = hz * 100;
        _Check("playing it",SYNPlay(&n),SYN_OKAY,SYN_OKAY);
        _Play(0.6);
        _Check(names[i],_Pitch(0.05,0.45),hz * 0.999,hz * 1.001);
        _Check("its loudness",_Loud(0.05,0.45,0),9500,13500);               // (A high sawtooth is rounded off)
        _Check("the quiet after it",_Loud(0.53,0.59,0),0,0);
        _Check("voices",SYNGetPlaying(),0,0);
    }
    //
    //      In time, though it is given all at once, and the last first
    //
    const uint32_t start = SYNGetTime();
    for (int i = 7;i >= 0;i--) { SYNNOTE n = plain;n.at = start + 100 + i * 200;n.length = 100;SYNPlay(&n); }
    _Check("waiting",SYNGetWaiting(),8,8);
    _Play(1.8);
    for (int i = 0;i < 8;i++) {
        _Check("before a note",_Loud(0.1 + i * 0.2 - 0.05,0.1 + i * 0.2 - 0.002,0),0,0);
        _Check("a note",_Loud(0.1 + i * 0.2 + 0.003,0.1 + i * 0.2 + 0.01,0),8000,13000);
    }
    //
    //      The envelope, the two sides, the slide and the filter
    //
    SYNNOTE n = plain;
    n.attack = 200;n.decay = 100;n.sustain = 128;n.release = 200;n.length = 600;SYNPlay(&n);_Play(1.0);
    const double top = _Loud(0.19,0.21,0);
    _Check("half way up",_Loud(0.095,0.105,0) / top,0.45,0.56);
    _Check("held",_Loud(0.4,0.5,0) / top,0.48,0.53);
    _Check("half gone",_Loud(0.695,0.705,0) / top,0.22,0.29);
    n = plain;n.pan = 0;SYNPlay(&n);_Play(0.6);
    _Check("left",_Loud(0.1,0.4,0),10500,13000);_Check("right",_Loud(0.1,0.4,1),0,0);
    n = plain;n.pan = 255;SYNPlay(&n);_Play(0.6);
    _Check("left",_Loud(0.1,0.4,0),0,0);_Check("right",_Loud(0.1,0.4,1),10500,13000);
    n = plain;n.frequency = 20000;n.slide = 80000;n.length = 1000;SYNPlay(&n);_Play(1.1);
    _Check("a slide's start",_Pitch(0,0.05),200,235);_Check("a slide's middle",_Pitch(0.48,0.52),485,515);_Check("a slide's end",_Pitch(0.93,0.98),750,800);
    n = plain;n.sound = SYN_SAWTOOTH;n.frequency = 20000;SYNPlay(&n);_Play(0.6);
    const double low = _Part(200,0.1,0.4),high = _Part(6000,0.1,0.4);
    n.cutoff = 800;SYNPlay(&n);_Play(0.6);
    _Check("what the filter leaves",_Part(200,0.1,0.4) / low,0.85,1.15);_Check("what it takes out",_Part(6000,0.1,0.4) / high,0,0.05);
    n = plain;n.sound = SYN_SQUARE;n.frequency = 310000;SYNPlay(&n);_Play(0.6);
    _Check("a note that shouldn't be there",_Part(48000 - 3100 * 15,0.1,0.4) / _Part(3100,0.1,0.4),0,0.005);
    n = plain;n.sound = SYN_NOISE;n.frequency = 400000;SYNPlay(&n);_Play(0.6);
    _Check("noise",_Loud(0.1,0.4,0),9000,13000);
    //
    //      Sounds that are given
    //
    int16_t wave[64],recording[8000];
    for (int i = 0;i < 64;i++) wave[i] = 20000 * sin(2 * M_PI * i * 2 / 64);          // Two turns in one
    for (int i = 0;i < 8000;i++) recording[i] = 20000 * sin(2 * M_PI * 500 * i / 8000);
    n = plain;n.sound = 9;
    _Check("one that wasn't given",SYNPlay(&n),SYN_NO_SOUND,SYN_NO_SOUND);
    _Check("a wave",SYNSetSound(9,wave,64,0) && SYNSetSound(10,recording,8000,8000) && !SYNSetSound(3,wave,64,0),1,1);
    SYNPlay(&n);_Play(0.6);
    _Check("a wave of two turns",_Pitch(0.05,0.45),879,881);
    n.sound = 10;n.frequency = 100;n.length = 0;SYNPlay(&n);_Play(1.2);
    _Check("a recording",_Pitch(0.05,0.95),499.5,500.5);_Check("at its end",_Loud(0.95,0.99,0),6900,7100);_Check("after it",_Loud(1.02,1.1,0),0,0);
    n.frequency = 200;SYNPlay(&n);_Play(0.7);
    _Check("twice as fast",_Pitch(0.05,0.45),999,1001);_Check("and as short",_Loud(0.52,0.6,0),0,0);
    //
    //      Too many, too loud, and stopping
    //
    n = plain;n.length = 3000;
    for (int i = 0;i < 20;i++) { n.frequency = 20000 + i * 1000;SYNPlay(&n); }
    _Play(0.5);
    _Check("voices",SYNGetPlaying(),SYN_VOICES,SYN_VOICES);_Check("all at once",_Loud(0.1,0.4,0),24000,32767);
    n.at = SYNGetTime() + 1000;SYNPlay(&n);
    SYNStop();_Play(0.1);
    _Check("stopped",_Loud(0.02,0.09,0) + SYNGetPlaying() + SYNGetWaiting(),0,0);
    n.at = SYNGetTime() + 100000;
    int given = 0;
    while (given < 1000 && SYNPlay(&n) == SYN_OKAY) given++;
    _Check("the most that wait",given,SYN_WAITING,SYN_WAITING);
    printf("The synthesiser : %d tests, %d wrong\n",tests,wrong);
    return wrong != 0;
}
