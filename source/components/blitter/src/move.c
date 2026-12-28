// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      move.c
//      Purpose :   Moves rectangles between internal RAM and the frame buffer, by DMA.
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      The frame buffer is never written through the cache here. That is slow, and writing a whole picture back
//      from it can, now and then, give the other core something wrong (found with Smalltalk-80, 27th December 2026).
//
//      A list for the DMA has four words for each row : its flags, size and length, where it is, the next, and one
//      that isn't used. There are two of each, so that one can be made while the other is being done.
//

#include <string.h>
#include "display_module.h"
#include "blitter_module_local.h"

#ifdef RUNTIME

bool MOVInitialise(void) { return true; }
void MOVWait(void) { }

void MOVRect(uint8_t *to,int toStride,const uint8_t *from,int fromStride,int bytes,int rows) {
    for (int i = 0;i < rows;i++) memmove(to + i * toStride,from + i * fromStride,bytes);
}

#else

#include "esp_attr.h"
#include "esp_heap_caps.h"
#include "esp_timer.h"
#include "esp_cache.h"
#include "esp_private/gdma.h"
#include "hal/cache_ll.h"
#include "hal/dma_types.h"

#define ROWS                (64)                                                    // The most in a list
#define BURST               (128)
#define TOO_LONG            (100000)                                                // Microseconds. A whole display takes 30000

static gdma_channel_handle_t reader,writer;
static dma_descriptor_align8_t *fromList[2],*toList[2];                             // Seen by the DMA, and the same past the cache
static int next = 0;
static volatile bool isMoving = false;

static bool IRAM_ATTR _Moved(gdma_channel_handle_t channel,gdma_event_data_t *event,void *user) {
    isMoving = false;
    return false;
}

bool MOVInitialise(void) {
    const gdma_channel_alloc_config_t from = { .direction = GDMA_CHANNEL_DIRECTION_TX,.flags.reserve_sibling = 1 };
    if (gdma_new_axi_channel(&from,&reader) != ESP_OK) return false;
    const gdma_channel_alloc_config_t to = { .direction = GDMA_CHANNEL_DIRECTION_RX,.sibling_chan = reader };
    if (gdma_new_axi_channel(&to,&writer) != ESP_OK) return false;
    uint32_t triggers = 0;                                                          // Joined, memory to memory
    gdma_get_free_m2m_trig_id_mask(reader,&triggers);
    if (triggers == 0) return false;
    gdma_trigger_t trigger = GDMA_MAKE_TRIGGER(GDMA_TRIG_PERIPH_M2M,0);
    trigger.instance_id = __builtin_ctz(triggers);
    const gdma_strategy_config_t strategy = { .owner_check = false,.auto_update_desc = false,.eof_till_data_popped = true };
    const gdma_transfer_config_t transfer = { .max_data_burst_size = BURST,.access_ext_mem = true };
    gdma_rx_event_callbacks_t callbacks = { .on_recv_eof = _Moved };
    if (gdma_connect(writer,trigger) != ESP_OK || gdma_connect(reader,trigger) != ESP_OK ||
        gdma_apply_strategy(reader,&strategy) != ESP_OK || gdma_apply_strategy(writer,&strategy) != ESP_OK ||
        gdma_config_transfer(reader,&transfer) != ESP_OK || gdma_config_transfer(writer,&transfer) != ESP_OK ||
        gdma_register_rx_event_callbacks(writer,&callbacks,NULL) != ESP_OK) return false;
    for (int i = 0;i < 4;i++) {
        void *p = heap_caps_aligned_calloc(128,ROWS,sizeof(dma_descriptor_align8_t),MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA);
        if (p == NULL) return false;
        esp_cache_msync(p,ROWS * sizeof(dma_descriptor_align8_t),ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_INVALIDATE);
        if (i < 2) fromList[i] = p; else toList[i - 2] = p;
    }
    return true;
}

/**
 * @brief      Wait until what was asked for has been done
 */
void MOVWait(void) {
    const int64_t from = esp_timer_get_time();
    while (isMoving) if (esp_timer_get_time() - from > TOO_LONG) ERROR("The display's DMA has stopped");
    __sync_synchronize();
}

static void _MakeList(dma_descriptor_align8_t *list,uint8_t *p,int stride,int bytes,int rows) {
    volatile dma_descriptor_align8_t *d = (volatile dma_descriptor_align8_t *)CACHE_LL_L2MEM_NON_CACHE_ADDR(list);
    for (int i = 0;i < rows;i++,p += stride) {
        const bool isLast = i == rows - 1;
        const dma_descriptor_align8_t row = { .dw0 = { .size = bytes,.length = bytes,.suc_eof = isLast,.owner = 1 },.buffer = p,.next = isLast ? NULL : list + i + 1 };
        d[i].dw0 = row.dw0;d[i].buffer = row.buffer;d[i].next = row.next;
    }
}

/**
 * @brief      Move a rectangle. It returns before it is done, but not before the one before it is. The rows are done in order, so
 *             it can be moved over itself if they are given in the order that doesn't spoil what is still to go.
 *
 * @param      to          Its first row's place
 * @param[in]  toStride    From one row to the next. It can be negative
 * @param[in]  from        Where it comes from
 * @param[in]  fromStride  The same for that. With 0 all the rows are the same one
 * @param[in]  bytes       How many bytes across, up to 4095
 * @param[in]  rows        How many rows
 */
void MOVRect(uint8_t *to,int toStride,const uint8_t *from,int fromStride,int bytes,int rows) {
    while (rows > 0) {
        const int n = (rows > ROWS) ? ROWS : rows;
        _MakeList(fromList[next],(uint8_t *)from,fromStride,bytes,n);
        _MakeList(toList[next],to,toStride,bytes,n);
        MOVWait();
        isMoving = true;
        __asm__ __volatile__("fence");
        if (gdma_start(writer,(intptr_t)toList[next]) != ESP_OK || gdma_start(reader,(intptr_t)fromList[next]) != ESP_OK) ERROR("The display's DMA");
        next ^= 1;
        to += n * toStride;from += n * fromStride;rows -= n;
    }
}

#endif
