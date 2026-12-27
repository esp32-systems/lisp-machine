// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      render.c
//      Purpose :   The display in the runtime : the frame buffer, shown in the window.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Any size will do here, so that programs can be tried at sizes the board hasn't got.
//

#include <runtime.h>

#define SMALLEST            (320)                                                   // Across. Three quarters of it down
#define LARGEST             (3840)

static uint8_t *frameBuffer = NULL;                                                 // As the board's
static SDL_Surface *frameSurface = NULL;

bool DSPIsPossible(int width,int height,int bits) {
    return frameBuffer == NULL && width >= SMALLEST && width <= LARGEST && height >= SMALLEST * 3 / 4 && height <= LARGEST && width % 16 == 0;
}

bool DSPGetSync(uint64_t *at,uint32_t *period) { return false; }                    // (The PC's own display is as it is.)

/**
 * @brief      Start the display : the frame buffer, all black, and the window made its size.
 */
void DSPInitialise(void) {
    if (frameBuffer != NULL) return;
    frameBuffer = calloc(DSP_STRIDE * DSP_HEIGHT,1);
    frameSurface = SDL_CreateSurfaceFrom(DSP_WIDTH,DSP_HEIGHT,(DSP_BITS == 16) ? SDL_PIXELFORMAT_RGB565 : SDL_PIXELFORMAT_BGR24,
                                         frameBuffer,DSP_STRIDE);
    if (mainWindow != NULL) SDL_SetWindowSize(mainWindow,DSP_WIDTH,DSP_HEIGHT);
}

uint32_t DSPGetFrames(void) { return 0; }
uint8_t *DSPGetFrameBuffer(void) { return frameBuffer; }

void DSPFlush(int y,int lines) { }                                                  // (The window is drawn from the frame buffer each frame.)

/**
 * @brief      Show the frame buffer, scaled to fit the window.
 *
 * @param      surface  The window's surface ; NULL (headless) draws nothing.
 */
void RNDRender(SDL_Surface *surface) {
    if (surface == NULL || frameSurface == NULL) return;
    SDL_BlitSurfaceScaled(frameSurface,NULL,surface,NULL,SDL_SCALEMODE_LINEAR);
}
