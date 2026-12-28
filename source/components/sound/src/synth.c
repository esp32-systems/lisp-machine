// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      synth.c
//      Purpose :   A synthesiser : 16 voices, and notes that are given in advance.
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Notes wait in a list, in order of when they start, and the sound's own task starts them. So music is steady whatever
//      Lisp is doing. The volume, the pitch and the filter are worked out for every STEP samples, and the volume is smoothed
//      between them.
//

#include <math.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include "synth_module.h"
#include "sound_module.h"

#ifndef RUNTIME
#include "esp_heap_caps.h"
#define _Allocate(n)        heap_caps_malloc(n,MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT)
#else
#define _Allocate(n)        malloc(n)
#endif

#define STEP                (32)                                                    // Samples : 0.7ms
#define SOFT                (0.35f)                                                 // One voice at its loudest. Several are added
#define QUICK               (4)                                                     // ms : the least that a note takes to go, or it clicks
#define TURN                (4294967296.0f)                                         // 2^32, once round a wave

typedef enum { IDLE,ATTACK,DECAY,HELD,RELEASE } STAGE;

typedef struct { int16_t *data;uint32_t count,rate; } SOUND;

typedef struct {
    STAGE stage;
    SYNNOTE note;
    uint32_t started,left;                                                          // When, and samples until it is let go
    uint32_t phase;                                                                 // For a wave
    double position;                                                                // For a recording
    float level,peak;                                                               // The envelope's, 0 to 1, and what it is let go from
    float frequency,change;                                                         // Hz, and how much more each step
    float low,band;                                                                 // The filter's
    uint32_t noise;
} VOICE;

static int rate = 48000;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static VOICE voices[SYN_VOICES];
static SYNNOTE *waiting = NULL;                                                     // The next to start is the last
static int waitingCount = 0;
static SOUND *sounds = NULL;
static uint64_t samples = 0;                                                        // Since it started
static uint32_t notes = 0;

static uint32_t _Time(void) { return (uint32_t)(samples * 1000 / rate); }

void SYNInitialise(int samplesPerSecond) {
    rate = samplesPerSecond;
    if (waiting == NULL) waiting = _Allocate(SYN_WAITING * sizeof(SYNNOTE));
    if (sounds == NULL && (sounds = _Allocate(SYN_SOUNDS * sizeof(SOUND))) != NULL) memset(sounds,0,SYN_SOUNDS * sizeof(SOUND));
}

static bool _HasSound(int n) { return n >= 0 && n < SYN_SOUNDS && (n <= SYN_NOISE || (n >= SYN_FIRST_OWN && sounds[n].data != NULL)); }

/**
 * @brief      Have a note played, at once or later
 *
 * @return     SYN_FULL if too many are waiting, or SYN_NO_SOUND if its sound was never given
 */
SYNRESULT SYNPlay(const SYNNOTE *note) {
    if (waiting == NULL || sounds == NULL) return SYN_NO_SOUND;
    pthread_mutex_lock(&lock);
    SYNRESULT r = !_HasSound(note->sound) ? SYN_NO_SOUND : (waitingCount == SYN_WAITING) ? SYN_FULL : SYN_OKAY;
    if (r == SYN_OKAY) {
        int i = waitingCount++;
        while (i > 0 && (int32_t)(waiting[i-1].at - note->at) <= 0) { waiting[i] = waiting[i-1];i--; } // Those at the same time stay in order
        waiting[i] = *note;
    }
    pthread_mutex_unlock(&lock);
    return r;
}

/**
 * @brief      Give it a wave, or a recording, to have a number
 *
 * @param[in]  count   How many samples
 * @param[in]  perSecond  A recording's samples each second. 0 if it is a wave, which goes round and round
 */
bool SYNSetSound(int number,const int16_t *data,uint32_t count,uint32_t perSecond) {
    if (sounds == NULL || number < SYN_FIRST_OWN || number >= SYN_SOUNDS || count < 2) return false;
    int16_t *copy = _Allocate((count + 1) * sizeof(int16_t));
    if (copy == NULL) return false;
    memcpy(copy,data,count * sizeof(int16_t));
    copy[count] = (perSecond == 0) ? copy[0] : 0;                                   // So that there is always a next one
    pthread_mutex_lock(&lock);
    for (int i = 0;i < SYN_VOICES;i++) if (voices[i].note.sound == number) voices[i].stage = IDLE;
    int16_t *old = sounds[number].data;
    sounds[number] = (SOUND){ copy,count,perSecond };
    pthread_mutex_unlock(&lock);
    free(old);
    return true;
}

void SYNStop(void) {
    pthread_mutex_lock(&lock);
    waitingCount = 0;
    for (int i = 0;i < SYN_VOICES;i++) if (voices[i].stage != IDLE) { voices[i].stage = RELEASE;voices[i].note.release = QUICK;voices[i].peak = voices[i].level; }
    pthread_mutex_unlock(&lock);
}

uint32_t SYNGetTime(void) {
    pthread_mutex_lock(&lock);
    const uint32_t t = _Time();
    pthread_mutex_unlock(&lock);
    return t;
}

int SYNGetWaiting(void) { return waitingCount; }

int SYNGetPlaying(void) {
    int n = 0;
    for (int i = 0;i < SYN_VOICES;i++) if (voices[i].stage != IDLE) n++;
    return n;
}

/**
 * @brief      Start a note. It has a voice that is free, or one that has been let go, or the one that started first.
 */
static void _Start(const SYNNOTE *n) {
    VOICE *v = &voices[0];
    for (int i = 0;i < SYN_VOICES;i++) {
        VOICE *w = &voices[i];
        const int a = (w->stage == IDLE) ? 0 : (w->stage == RELEASE) ? 1 : 2,b = (v->stage == IDLE) ? 0 : (v->stage == RELEASE) ? 1 : 2;
        if (a < b || (a == b && (int32_t)(w->started - v->started) < 0)) v = w;
    }
    const SOUND *s = &sounds[n->sound];
    const bool isRecording = n->sound >= SYN_FIRST_OWN && s->rate != 0;
    memset(v,0,sizeof(VOICE));
    v->note = *n;v->stage = ATTACK;v->started = notes++;v->noise = 0x12345678 + notes * 2654435761u;
    v->frequency = n->frequency / 100.0f;
    uint32_t length = (uint32_t)((uint64_t)n->length * rate / 1000);
    if (n->length == 0) length = isRecording ? (uint32_t)(s->count / (s->rate * v->frequency / rate + 1e-9)) + 1 : (uint32_t)rate / 4;
    v->left = length;
    if (n->slide != 0) v->change = (n->slide / 100.0f - v->frequency) * STEP / (length + 1);
}

/**
 * @brief      Take the envelope on by a step
 *
 * @return     Its level then
 */
static float _Envelope(VOICE *v) {
    const float step = STEP * 1000.0f / rate,sustain = v->note.sustain / 255.0f;
    if (v->stage != RELEASE) {
        if (v->left <= STEP) { v->stage = RELEASE;v->peak = v->level; } else v->left -= STEP;
    }
    switch (v->stage) {
        case ATTACK:
            v->level += step / ((v->note.attack < 1) ? 1 : v->note.attack);
            if (v->level >= 1) { v->level = 1;v->stage = DECAY; }
            break;
        case DECAY:
            v->level -= (1 - sustain) * step / ((v->note.decay < 1) ? 1 : v->note.decay);
            if (v->level <= sustain) { v->level = sustain;v->stage = HELD; }
            break;
        case RELEASE:
            v->level -= v->peak * step / ((v->note.release < QUICK) ? QUICK : v->note.release);
            if (v->level <= 0 || v->peak <= 0) v->level = 0;
            break;
        default:
            break;
    }
    return v->level;
}

/**
 * @brief      Round off a jump in a wave, as one that is too sharp makes notes that shouldn't be there
 *
 * @param[in]  t   Where in the wave it is, 0 to 1, with the jump at 0
 * @param[in]  dt  How far that goes each sample
 */
static inline float _Round(float t,float dt) {
    if (t < dt) { t /= dt;return t + t - t * t - 1; }
    if (t > 1 - dt) { t = (t - 1) / dt;return t * t + t + t + 1; }
    return 0;
}

/**
 * @brief      A step of a voice's sound, before its volume
 */
static void _Wave(VOICE *v,float *out) {
    const SOUND *s = &sounds[v->note.sound];
    if (v->note.sound >= SYN_FIRST_OWN && s->rate != 0) {
        const double by = (double)s->rate * v->frequency / rate;
        for (int i = 0;i < STEP;i++,v->position += by) {
            const uint32_t at = (uint32_t)v->position;
            if (at + 1 >= s->count) { out[i] = 0;v->left = 0;continue; }
            const float part = (float)(v->position - at);
            out[i] = (s->data[at] + (s->data[at+1] - s->data[at]) * part) / 32768.0f;
        }
        return;
    }
    const float dt = (v->frequency < rate * 0.45f) ? v->frequency / rate : 0.45f;
    const uint32_t by = (uint32_t)(dt * TURN);
    for (int i = 0;i < STEP;i++,v->phase += by) {
        const float t = v->phase / TURN;
        switch (v->note.sound) {
            case SYN_SINE: {                                                        // Near enough : it is within 0.1%
                const float x = 2 * t - 1,y = -4 * x * (1 - fabsf(x));
                out[i] = 0.225f * (y * fabsf(y) - y) + y;
                break;
            }
            case SYN_TRIANGLE:  out[i] = (t < 0.25f) ? 4 * t : (t < 0.75f) ? 2 - 4 * t : 4 * t - 4;break;
            case SYN_SAWTOOTH:  out[i] = 2 * t - 1 - _Round(t,dt);break;
            case SYN_SQUARE:    out[i] = ((t < 0.5f) ? 1 : -1) + _Round(t,dt) - _Round((t < 0.5f) ? t + 0.5f : t - 0.5f,dt);break;
            case SYN_NOISE:                                                         // A new one 16 times each turn, so it has a pitch of sorts
                if (((v->phase + by) ^ v->phase) >> 28 != 0 || by >> 28 != 0) { v->noise ^= v->noise << 13;v->noise ^= v->noise >> 17;v->noise ^= v->noise << 5; }
                out[i] = (int32_t)v->noise / 2147483648.0f;
                break;
            default: {
                const float x = t * s->count;
                const uint32_t at = ((uint32_t)x < s->count) ? (uint32_t)x : s->count - 1;
                out[i] = (s->data[at] + (s->data[at+1] - s->data[at]) * (x - at)) / 32768.0f;
            }
        }
    }
}

/**
 * @brief      Add a step of a voice to the sound
 */
static void _Voice(VOICE *v,float *left,float *right) {
    float out[STEP];
    const float from = v->level;
    _Wave(v,out);
    const float to = _Envelope(v),loud = v->note.volume / 255.0f * SOFT;
    if (v->note.cutoff > 0) {
        const float f = 2 * sinf(3.14159265f * ((v->note.cutoff < rate / 6) ? v->note.cutoff : rate / 6) / rate);
        for (int i = 0;i < STEP;i++) {
            v->low += f * v->band;
            v->band += f * (out[i] - v->low - 1.2f * v->band);
            out[i] = v->low;
        }
    }
    const float l = loud * ((v->note.pan <= 128) ? 1 : (255 - v->note.pan) / 127.0f),r = loud * ((v->note.pan >= 128) ? 1 : v->note.pan / 128.0f);
    for (int i = 0;i < STEP;i++) {
        const float level = from + (to - from) * i / STEP;
        left[i] += out[i] * level * l;right[i] += out[i] * level * r;
    }
    v->frequency += v->change;
    if (v->stage == RELEASE && v->level <= 0) v->stage = IDLE;
}

/**
 * @brief      Too loud is squashed, not cut off
 */
static inline int16_t _Output(float x) {
    if (x > 0.6f) x = 0.6f + 0.4f * (x - 0.6f) / (x - 0.2f);
    if (x < -0.6f) x = -0.6f + 0.4f * (x + 0.6f) / (-x - 0.2f);
    return (int16_t)(x * 32767);
}

/**
 * @brief      The sound's source. frames has to be a multiple of 32.
 */
void SYNRender(int16_t *stereo,int frames) {
    pthread_mutex_lock(&lock);
    for (int done = 0;done < frames;done += STEP,samples += STEP) {
        float left[STEP] = { 0 },right[STEP] = { 0 };
        while (waitingCount > 0 && (int32_t)(_Time() - waiting[waitingCount-1].at) >= 0) { waitingCount--;_Start(&waiting[waitingCount]); }
        for (int i = 0;i < SYN_VOICES;i++) if (voices[i].stage != IDLE) _Voice(&voices[i],left,right);
        for (int i = 0;i < STEP;i++) { *stereo++ = _Output(left[i]);*stereo++ = _Output(right[i]); }
    }
    pthread_mutex_unlock(&lock);
}
