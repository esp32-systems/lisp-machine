// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      main.c
//      Purpose :   How fast code made while running, memory and drawing are on the board, before a compiler is designed for it.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Everything is run with the display on, as it always is. Times are nanoseconds for one of what the
//      line says, at 360MHz (2.8ns a clock). "Both" is while the other core does the same, in its own memory.
//      It goes round for ever, so that the log can be read at any time. All of it is on the screen too.
//

#include "lispm.h"
#include <string.h>

#ifdef RUNTIME
int MAINPROGRAM(void) { LOG("This is only for the board.");return 0; }
#else

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/semphr.h"
#include "esp_heap_caps.h"
#include "esp_cache.h"
#include "esp_timer.h"
#include "esp_async_memcpy.h"
#include "driver/ppa.h"

typedef uint32_t (*KERNEL)(uint32_t count,void *a,void *b);
#define KERNELS(X)          X(k_add) X(k_fib) X(k_cons) X(k_walk) X(k_read) X(k_write)
#define DECLARE(k)          extern uint8_t k[],k##_end[];
KERNELS(DECLARE)

#define LINE                (64)
#define ALIGN(n)            (((n) + LINE - 1) & ~(LINE - 1))
#define BIG                 (2 * 1024 * 1024)

static int row = 0;

static void _Say(const char *text) {
    static uint32_t before = 0,when = 0;
    const uint32_t frames = DSPGetFrames(),now = COMClock();
    LOG("%-100s %5.1fHz",(char *)text,(frames - before) * 1000.0f / (now - when + 0.001f));
    before = frames;when = now;
    if (DSPGetFrameBuffer() == NULL) return;
    const int y = 8 + row * 10,x = 8 + ((y > DSP_HEIGHT - 20) ? DSP_WIDTH / 2 : 0);
    DSPText(x,(y > DSP_HEIGHT - 20) ? y - (DSP_HEIGHT - 28) / 10 * 10 : y,1,text,0xFFFFFF);
    DSPFlush(0,DSP_HEIGHT);
    row++;
}

static uint8_t *_Get(size_t size,bool internal) {
    uint8_t *p = heap_caps_aligned_calloc(LINE,1,ALIGN(size),internal ? (MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT) : MALLOC_CAP_SPIRAM);
    if (p == NULL) LOG("No room for %d",(int)size);
    return p;
}

/**
 * @brief      Make what has been written there into something that can be run.
 */
static void _MakeCode(void *p,size_t size) {
    esp_cache_msync(p,ALIGN(size),ESP_CACHE_MSYNC_FLAG_DIR_C2M);
    esp_cache_msync(p,ALIGN(size),ESP_CACHE_MSYNC_FLAG_DIR_M2C | ESP_CACHE_MSYNC_FLAG_TYPE_INST);
}

static KERNEL _Copy(const uint8_t *from,const uint8_t *end,bool internal) {
    uint8_t *p = _Get(end - from,internal);
    if (p == NULL) return NULL;
    memcpy(p,from,end - from);
    _MakeCode(p,end - from);
    return (KERNEL)p;
}

// *******************************************************************************************
//
//                                      Timing, on one core or both
//
// *******************************************************************************************

typedef struct { KERNEL k;uint32_t count;void *a,*b; } JOB;
static JOB other;
static SemaphoreHandle_t go,done;

static void _Other(void *unused) {
    while (true) {
        xSemaphoreTake(go,portMAX_DELAY);
        other.k(other.count,other.a,other.b);
        xSemaphoreGive(done);
    }
}

static float _Time(JOB j,JOB *second) {
    if (second != NULL) { other = *second;xSemaphoreGive(go); }
    const int64_t from = esp_timer_get_time();
    j.k(j.count,j.a,j.b);
    const int64_t us = esp_timer_get_time() - from;
    if (second != NULL) xSemaphoreTake(done,portMAX_DELAY);
    return us * 1000.0f;
}

/**
 * @brief      A kernel, from code in internal RAM and in PSRAM, alone and with both cores.
 */
static void _Run(const char *name,const uint8_t *from,const uint8_t *end,uint32_t count,float ops,void *a,void *b,void *a2,void *b2) {
    char text[100];
    int n = snprintf(text,sizeof(text),"%-34s",name);
    for (int internal = 1;internal >= 0;internal--) {
        KERNEL k = _Copy(from,end,internal);
        if (k == NULL || a == NULL || a2 == NULL) return;
        JOB one = { k,count,a,b },two = { k,count,a2,b2 };
        _Time(one,NULL);
        const float alone = _Time(one,NULL) / ops,both = _Time(one,&two) / ops;
        n += snprintf(text + n,sizeof(text) - n," %s %6.1f both %6.1f",internal ? "RAM" : " PSRAM",alone,both);
        heap_caps_free((void *)k);
    }
    _Say(text);
}

// *******************************************************************************************
//
//                                      What to time
//
// *******************************************************************************************

/**
 * @brief      A list that goes round and round, its conses in order, or anywhere.
 */
static void _MakeList(uint32_t *p,int conses,bool shuffled) {
    static uint32_t seed = 1;
    uint32_t *order = heap_caps_malloc(conses * 4,MALLOC_CAP_SPIRAM);
    for (int i = 0;i < conses;i++) order[i] = i;
    for (int i = conses - 1;shuffled && i > 0;i--) {
        seed = seed * 1103515245 + 12345;
        const int j = (seed >> 8) % (i + 1);
        const uint32_t t = order[i];order[i] = order[j];order[j] = t;
    }
    for (int i = 0;i < conses;i++) { p[order[i] * 2] = 4;p[order[i] * 2 + 1] = (uint32_t)(p + order[(i + 1) % conses] * 2); }
    heap_caps_free(order);
}

static void _Lists(int size,bool internal) {
    char name[50];
    uint8_t *a = _Get(size,internal),*b = _Get(size,internal);
    for (int shuffled = 0;shuffled < 2 && a != NULL && b != NULL;shuffled++) {
        _MakeList((uint32_t *)a,size / 8,shuffled);_MakeList((uint32_t *)b,size / 8,shuffled);
        snprintf(name,sizeof(name),"List, %dK of %s, %s",size / 1024,internal ? "RAM" : "PSRAM",shuffled ? "anywhere" : "in order");
        _Run(name,k_walk,k_walk_end,200000,200000,a,NULL,b,NULL);
    }
    heap_caps_free(a);heap_caps_free(b);
}

static void _Conses(int size,bool internal) {
    char name[50];
    uint8_t *a = _Get(size,internal),*b = _Get(size,internal);
    snprintf(name,sizeof(name),"Make a cons, in %dK of %s",size / 1024,internal ? "RAM" : "PSRAM");
    if (a != NULL && b != NULL) _Run(name,k_cons,k_cons_end,400000,400000,a,a + size,b,b + size);
    heap_caps_free(a);heap_caps_free(b);
}

/**
 * @brief      A program too big for the caches : pieces of 64 bytes, each jumping to another one somewhere else.
 */
static void _BigCode(int size) {
    const int pieces = size / 64;
    uint32_t *code = (uint32_t *)_Get(size + 64,false);
    uint16_t *order = malloc(pieces * 2);
    if (code == NULL || order == NULL) return;
    for (int i = 0;i < pieces;i++) order[i] = i;
    uint32_t seed = 7;
    for (int i = pieces - 1;i > 1;i--) {                                            // (The first stays first.)
        seed = seed * 1103515245 + 12345;
        const int j = (seed >> 8) % i + 1;
        const uint16_t t = order[i];order[i] = order[j];order[j] = t;
    }
    for (int i = 0;i < pieces;i++) {
        uint32_t *p = code + order[i] * 16;
        for (int k = 0;k < 15;k++) p[k] = 0x00130313;                               // addi t1,t1,1
        if (i == pieces - 1) { p[15] = 0x00008067;break; }                          // ret
        const int32_t to = (order[i + 1] * 16 - (order[i] * 16 + 15)) * 4;
        p[15] = 0x6F | (to & 0xFF000) | ((to >> 11 & 1) << 20) | ((to >> 1 & 0x3FF) << 21) | ((to >> 20 & 1) << 31); // j
    }
    _MakeCode(code,size);
    char text[100];
    JOB j = { (KERNEL)code,0,NULL,NULL };
    _Time(j,NULL);
    float ns = 0;
    for (int i = 0;i < 8;i++) ns += _Time(j,NULL);
    snprintf(text,sizeof(text),"%4dK of code in PSRAM, an instruction   %6.2f",size / 1024,ns / 8 / (pieces * 16));
    _Say(text);
    free(order);heap_caps_free(code);
}

static bool IRAM_ATTR _Copied(async_memcpy_handle_t handle,async_memcpy_event_t *event,void *context) {
    BaseType_t woken = pdFALSE;
    xSemaphoreGiveFromISR((SemaphoreHandle_t)context,&woken);
    return woken == pdTRUE;
}

/**
 * @brief      Drawing : 256 lines of the picture, in megabytes a second.
 */
static void _Drawing(void) {
    char text[100];
    const int lines = 256,rows = 16,strip = DSP_STRIDE * rows,bytes = DSP_STRIDE * lines;
    uint8_t *fb = DSPGetFrameBuffer(),*from = _Get(strip,true),*other = _Get(bytes,false);
    #define SPEED(name,code) { const int64_t t = esp_timer_get_time();code;\
        snprintf(text,sizeof(text),"%-41s%6.1f MB/s",name,(float)bytes / (esp_timer_get_time() - t));_Say(text); }
    SPEED("CPU fills the picture",memset(fb,0x10,bytes);DSPFlush(0,lines));
    SPEED("CPU copies from RAM",for (int i = 0;i < lines;i += rows) memcpy(fb + i * DSP_STRIDE,from,strip);DSPFlush(0,lines));
    SPEED("CPU copies from PSRAM",memcpy(fb,other,bytes);DSPFlush(0,lines));

    async_memcpy_handle_t dma = NULL;
    async_memcpy_config_t config = { .backlog = 8,.dma_burst_size = 128 };
    SemaphoreHandle_t copied = xSemaphoreCreateCounting(64,0);
    if (esp_async_memcpy_install_gdma_axi(&config,&dma) == ESP_OK) {
        esp_err_t e = ESP_OK;
        SPEED("DMA copies strips from RAM",for (int i = 0;i < lines && e == ESP_OK;i += rows) {
            esp_cache_msync(from,strip,ESP_CACHE_MSYNC_FLAG_DIR_C2M);
            e = esp_async_memcpy(dma,fb + i * DSP_STRIDE,from,strip,_Copied,copied);
            if (e == ESP_OK) xSemaphoreTake(copied,portMAX_DELAY); });
        if (e != ESP_OK) LOG("DMA : %d",e);
        SPEED("DMA copies from PSRAM",e = esp_async_memcpy(dma,fb,other,bytes,_Copied,copied);if (e == ESP_OK) xSemaphoreTake(copied,portMAX_DELAY));
        if (e != ESP_OK) LOG("DMA : %d",e);
        esp_async_memcpy_uninstall(dma);
    }
    ppa_client_handle_t filler = NULL,mover = NULL;
    ppa_client_config_t fill = { .oper_type = PPA_OPERATION_FILL },srm = { .oper_type = PPA_OPERATION_SRM };
    const uint32_t size = ALIGN(DSP_STRIDE * DSP_HEIGHT);
    if (ppa_register_client(&fill,&filler) == ESP_OK) {
        ppa_fill_oper_config_t f = { .out = { .buffer = fb,.buffer_size = size,.pic_w = DSP_WIDTH,.pic_h = DSP_HEIGHT,
            .fill_cm = (DSP_BITS == 16) ? PPA_FILL_COLOR_MODE_RGB565 : PPA_FILL_COLOR_MODE_RGB888 },
            .fill_block_w = DSP_WIDTH,.fill_block_h = lines,.fill_argb_color = { .val = 0xFF202040 },.mode = PPA_TRANS_MODE_BLOCKING };
        esp_err_t e = ESP_OK;
        SPEED("Pixel hardware fills",e = ppa_do_fill(filler,&f));
        if (e != ESP_OK) LOG("PPA fill : %d",e);
        ppa_unregister_client(filler);
    }
    if (ppa_register_client(&srm,&mover) == ESP_OK) {
        const ppa_srm_color_mode_t cm = (DSP_BITS == 16) ? PPA_SRM_COLOR_MODE_RGB565 : PPA_SRM_COLOR_MODE_RGB888;
        ppa_srm_oper_config_t m = { .in = { .buffer = other,.pic_w = DSP_WIDTH,.pic_h = lines,.block_w = DSP_WIDTH,.block_h = lines,.srm_cm = cm },
            .out = { .buffer = fb,.buffer_size = size,.pic_w = DSP_WIDTH,.pic_h = DSP_HEIGHT,.srm_cm = cm },
            .rotation_angle = PPA_SRM_ROTATION_ANGLE_0,.scale_x = 1,.scale_y = 1,.mode = PPA_TRANS_MODE_BLOCKING };
        esp_err_t e = ESP_OK;
        SPEED("Pixel hardware copies from PSRAM",e = ppa_do_scale_rotate_mirror(mover,&m));
        if (e != ESP_OK) LOG("PPA copy : %d",e);
        ppa_unregister_client(mover);
    }
    vSemaphoreDelete(copied);
    heap_caps_free(from);heap_caps_free(other);
}

static void _All(void) {
    char text[100];
    row = 0;
    DSPFillRect(0,0,DSP_WIDTH,DSP_HEIGHT,0x000040);
    snprintf(text,sizeof(text),"%d x %d x %d, L2 cache %dK, internal RAM free %dK, the biggest piece %dK",DSP_WIDTH,DSP_HEIGHT,DSP_BITS,
             CONFIG_CACHE_L2_CACHE_SIZE / 1024,(int)(heap_caps_get_free_size(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT) / 1024),
             (int)(heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT) / 1024));
    _Say(text);
    static uint32_t cell[2][16];
    _Run("Add fixnums, with checks",k_add,k_add_end,1000000,1000000,cell[0],NULL,cell[1],NULL);
    _Run("Call and return (fib)",k_fib,k_fib_end,22,57313,cell[0],NULL,cell[1],NULL);
    _Conses(64 * 1024,true);
    _Conses(BIG,false);
    _Lists(32 * 1024,true);_Lists(128 * 1024,true);
    _Lists(32 * 1024,false);_Lists(256 * 1024,false);_Lists(BIG,false);
    uint8_t *a = _Get(BIG,false),*b = _Get(BIG,false);
    _Run("Read 32 bytes of PSRAM",k_read,k_read_end,BIG / 32,BIG / 32,a,NULL,b,NULL);
    _Run("Write 32 bytes of PSRAM",k_write,k_write_end,BIG / 32,BIG / 32,a,NULL,b,NULL);
    heap_caps_free(a);heap_caps_free(b);
    for (int size = 8;size <= 512;size *= 4) _BigCode(size * 1024);
    _Drawing();
}

int MAINPROGRAM(void) {
    #ifdef TEST_MODE
    DSPSetModeText(TEST_MODE);
    #endif
    DSPInitialise();
    go = xSemaphoreCreateBinary();done = xSemaphoreCreateBinary();
    xTaskCreatePinnedToCore(_Other,"other",8192,NULL,5,NULL,1);
    COMWait(2000);
    while (true) {
        _All();
        const uint32_t from = DSPGetFrames();
        COMWait(1000);
        LOG("The display showed %d frames in a second. Done.",(int)(DSPGetFrames() - from));
        for (int i = 0;i < 10000 / 20;i++) { CTLUpdate();COMWait(20); }
    }
}
#endif
