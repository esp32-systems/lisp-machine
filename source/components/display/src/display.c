// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      display.c
//      Purpose :   The HDMI display on the board : MIPI DSI to the LT8912B bridge.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      The DSI's DPI controller reads the frame buffer, in PSRAM, by DMA, continually. The
//      CPU writes it through the cache, so lines written must be flushed (DSPFlush) before
//      the DMA sees them.
//
//      It is always 24 bit. This chip (before revision 3) can't turn 16 bit pixels into the 24
//      that the bridge wants : it stops after a frame. Sent as 16 bit, the bridge shows nothing.
//
//      Each size is a line in sizes[]. The pixel clock must be one that the chip can make : its
//      source (160 or 240MHz) divided by a whole number. The bridge is told the same clock, so
//      if it isn't, the two don't agree. (Espressif's own 1024 x 768 asks for 56MHz, and gets
//      60, which is why it isn't used.)
//
// *******************************************************************************************
// *******************************************************************************************

#ifndef RUNTIME                                                                     // The runtime has its own (render.c).

#include <string.h>
#include "display_module.h"
#include "display_module_local.h"
#include "esp_lcd_lt8912b.h"
#include "esp_lcd_panel_ops.h"
#include "esp_lcd_panel_io.h"
#include "esp_ldo_regulator.h"
#include "esp_cache.h"
#include "driver/i2c_master.h"
#include "esp_timer.h"

typedef struct {
    int width,height;
    int source,clock;                                                               // MHz : 160 or 240, and the pixels'
    int hFront,hSync,hBack;                                                         // Pixels
    int vFront,vSync,vBack;                                                         // Lines
    int aspect;
} SIZE;

static const SIZE sizes[] = {
    { 1280,720,160,80,408,32,80,3,5,13,LT8912B_ASPECT_RATION_16_9 },                // 1800 x 741 : 59.98Hz. What every other system uses
    { 1024,768,240,60,128,32,80,3,4,16,LT8912B_ASPECT_RATION_4_3 },                 // 1264 x 791 : 60.01Hz. VESA's reduced blanking, but for hFront
};
#define SIZES               ((int)(sizeof(sizes) / sizeof(sizes[0])))

static uint8_t *frameBuffer = NULL;
static uint32_t period = 0;
static uint32_t framesShown = 0;
static uint32_t syncAt = 0;                                                         // The low half of the time

static const SIZE *_Find(int width,int height) {
    for (int i = 0;i < SIZES;i++) if (sizes[i].width == width && sizes[i].height == height) return &sizes[i];
    return NULL;
}

bool DSPIsPossible(int width,int height) { return frameBuffer == NULL && _Find(width,height) != NULL; }

/**
 * @brief      Create an LT8912B register interface on the board's I2C bus.
 *
 * @param[in]  address  I2C address (the bridge has three : main, CEC/DSI, AVI)
 *
 * @return     The interface.
 */
static esp_lcd_panel_io_handle_t _CreateIO(int address) {
    esp_lcd_panel_io_handle_t io = NULL;
    esp_lcd_panel_io_i2c_config_t config = LT8912B_IO_CFG(LT8912B_I2C_HZ,address);
    if (esp_lcd_new_panel_io_i2c((i2c_master_bus_handle_t)COMGetI2CBus(),&config,&io) != ESP_OK) ERROR("LT8912B I2C");
    return io;
}

static bool IRAM_ATTR _Sync(esp_lcd_panel_handle_t panel,esp_lcd_dpi_panel_event_data_t *data,void *context) {
    framesShown++;
    __atomic_store_n(&syncAt,(uint32_t)esp_timer_get_time(),__ATOMIC_RELEASE);
    return false;
}

bool DSPGetSync(uint64_t *at,uint32_t *length) {
    const uint32_t when = __atomic_load_n(&syncAt,__ATOMIC_ACQUIRE);
    if (when == 0) return false;
    const uint64_t now = esp_timer_get_time();
    *at = now - (uint32_t)((uint32_t)now - when);
    *length = period;
    return true;
}

/**
 * @brief      Start the display : power the DSI PHY, set up the bus and the bridge. The frame buffer is black.
 */
void DSPInitialise(void) {                                                          // (Its interrupts are on the core it is called on.)
    if (frameBuffer != NULL) return;
    const SIZE *s = _Find(DSP_WIDTH,DSP_HEIGHT);
    const int across = s->width + s->hFront + s->hSync + s->hBack,down = s->height + s->vFront + s->vSync + s->vBack;
    period = across * down / s->clock;

    esp_ldo_channel_handle_t ldo = NULL;                                            // Power the DSI PHY.
    esp_ldo_channel_config_t ldoConfig = { .chan_id = DSI_PHY_LDO_CHANNEL,.voltage_mv = DSI_PHY_LDO_MV };
    if (esp_ldo_acquire_channel(&ldoConfig,&ldo) != ESP_OK) ERROR("DSI LDO");

    esp_lcd_dsi_bus_handle_t dsiBus = NULL;                                         // The DSI bus (and its PHY).
    esp_lcd_dsi_bus_config_t busConfig = {
        .bus_id = 0,.num_data_lanes = DSI_LANES,.phy_clk_src = 0,.lane_bit_rate_mbps = DSI_LANE_MBPS,
    };
    if (esp_lcd_new_dsi_bus(&busConfig,&dsiBus) != ESP_OK) ERROR("DSI bus");

    esp_lcd_panel_lt8912b_io_t io = {                                               // The bridge's registers.
        .main = _CreateIO(LT8912B_IO_I2C_MAIN_ADDRESS),
        .cec_dsi = _CreateIO(LT8912B_IO_I2C_CEC_ADDRESS),
        .avi = _CreateIO(LT8912B_IO_I2C_AVI_ADDRESS),
    };
    esp_lcd_dpi_panel_config_t dpiConfig = {
        .dpi_clk_src = (s->source == 160) ? MIPI_DSI_DPI_CLK_SRC_PLL_F160M : MIPI_DSI_DPI_CLK_SRC_PLL_F240M,
        .dpi_clock_freq_mhz = s->clock,
        .in_color_format = LCD_COLOR_FMT_RGB888,
        .out_color_format = LCD_COLOR_FMT_RGB888,
        .num_fbs = 1,
        .video_timing = {
            .h_size = s->width,.hsync_front_porch = s->hFront,.hsync_pulse_width = s->hSync,.hsync_back_porch = s->hBack,
            .v_size = s->height,.vsync_front_porch = s->vFront,.vsync_pulse_width = s->vSync,.vsync_back_porch = s->vBack,
        },
        .flags.disable_lp = true,
    };
    lt8912b_vendor_config_t vendorConfig = {
        .mipi_config = { .dsi_bus = dsiBus,.dpi_config = &dpiConfig,.lane_num = DSI_LANES },
        .video_timing = {
            .hfp = s->hFront,.hs = s->hSync,.hbp = s->hBack,.hact = s->width,.htotal = across,
            .vfp = s->vFront,.vs = s->vSync,.vbp = s->vBack,.vact = s->height,.vtotal = down,
            .h_polarity = 1,.v_polarity = 0,.vic = 0,.aspect_ratio = s->aspect,.pclk_mhz = s->clock,
        },
    };
    esp_lcd_panel_dev_config_t panelConfig = {
        .bits_per_pixel = 24,                                                       // (What the bridge is sent.)
        .rgb_ele_order = LCD_RGB_ELEMENT_ORDER_RGB,
        .reset_gpio_num = -1,
        .vendor_config = &vendorConfig,
    };
    esp_lcd_panel_handle_t panel = NULL;
    if (esp_lcd_new_panel_lt8912b(&io,&panelConfig,&panel) != ESP_OK) ERROR("LT8912B panel");
    if (esp_lcd_panel_reset(panel) != ESP_OK) ERROR("LT8912B reset");
    if (esp_lcd_panel_init(panel) != ESP_OK) ERROR("LT8912B init");

    void *fb = NULL;
    if (esp_lcd_dpi_panel_get_frame_buffer(panel,1,&fb) != ESP_OK) ERROR("Frame buffer");
    frameBuffer = (uint8_t *)fb;
    const esp_lcd_dpi_panel_event_callbacks_t events = { .on_vsync = _Sync };
    if (esp_lcd_dpi_panel_register_event_callbacks(panel,&events,NULL) != ESP_OK) LOG("The display's frames can't be followed");
    memset(frameBuffer,0,DSP_STRIDE * DSP_HEIGHT);
    DSPFlush(0,DSP_HEIGHT);
}

uint32_t DSPGetFrames(void) { return __atomic_load_n(&framesShown,__ATOMIC_RELAXED); }

//
//      The blitter writes the frame buffer by DMA, so what the cache has of it is out of date, and is forgotten the next
//      time that the CPU wants it (for a picture of the display). Whatever the CPU writes has to be flushed before then.
//
static volatile bool isStale = false;

void DSPHasChanged(void) { isStale = true; }

uint8_t *DSPGetFrameBuffer(void) {
    if (isStale) {
        isStale = false;
        esp_cache_msync(frameBuffer,DSP_STRIDE * DSP_HEIGHT,ESP_CACHE_MSYNC_FLAG_DIR_M2C);
    }
    return frameBuffer;
}

/**
 * @brief      Write lines from the cache to the frame buffer, so that they are shown.
 */
void DSPFlush(int y,int lines) {
    if (y < 0) { lines += y;y = 0; }
    if (y + lines > DSP_HEIGHT) lines = DSP_HEIGHT - y;
    if (lines <= 0 || frameBuffer == NULL) return;
    esp_cache_msync(frameBuffer + y * DSP_STRIDE,lines * DSP_STRIDE,
                    ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
}

#endif
