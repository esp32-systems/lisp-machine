// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      uext.c
//      Purpose :   The UEXT connector : I2C, SPI, and pins of its own.
//      Date :      28th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Each part is set up the first time it is used, and has its pins from then on. A pin that nothing has can be used alone.
//

#include <string.h>
#include "driver/gpio.h"
#include "driver/i2c_master.h"
#include "driver/spi_master.h"
#include "esp_rom_sys.h"
#include "esp_heap_caps.h"
#include "common_module.h"
#include "uext_module.h"

#define I2C_CLOCK           (100000)
#define WAIT_MS             (100)
#define I2C_NUMBER          (0)                                                     // 1 is the display's and the sound's
#define SOME                (512)
#define FIRST               (3)
#define LAST                (10)

typedef enum { FREE,SERIAL,I2C,SPI,ALONE } OWNER;

static const gpio_num_t pins[LAST + 1] = { [3] = 37,[4] = 38,[5] = 23,[6] = 22,[7] = 54,[8] = 53,[9] = 4,[10] = 5 };
static OWNER owners[LAST + 1];
static i2c_master_bus_handle_t bus = NULL;
static spi_device_handle_t spi = NULL;
static DMA_ATTR __attribute__((aligned(128))) uint8_t buffer[SOME];                // Some at a time, as there is little internal RAM left
static bool hasSPI = false;

static bool _Take(int from,int to,OWNER owner) {
    for (int i = from;i <= to;i++) if (owners[i] != FREE && owners[i] != owner) return false;
    for (int i = from;i <= to;i++) owners[i] = owner;
    return true;
}

UEXRESULT UEXSerial(int baud,int bits,int parity) {
    if (!_Take(3,4,SERIAL)) return UEX_IN_USE;
    COMUartSetup(baud,bits,parity);
    return UEX_OKAY;
}

/**
 * @brief      Write to something on the I2C bus, read from it, or write and then read
 */
UEXRESULT UEXI2C(int address,const uint8_t *out,int outCount,uint8_t *in,int inCount) {
    if (address < 0 || address > 127 || outCount < 0 || inCount < 0 || outCount > UEX_MOST || inCount > UEX_MOST) return UEX_WRONG;
    if (!_Take(5,6,I2C)) return UEX_IN_USE;
    if (bus == NULL) {
        i2c_master_bus_config_t config = { .clk_source = I2C_CLK_SRC_DEFAULT,.i2c_port = I2C_NUMBER,.sda_io_num = pins[6],.scl_io_num = pins[5],
                                           .glitch_ignore_cnt = 7,.flags.enable_internal_pullup = true };
        if (i2c_new_master_bus(&config,&bus) != ESP_OK) return UEX_WRONG;
    }
    if (outCount == 0 && inCount == 0) return (i2c_master_probe(bus,address,WAIT_MS) == ESP_OK) ? UEX_OKAY : UEX_NO_ANSWER;
    i2c_master_dev_handle_t device;
    const i2c_device_config_t config = { .dev_addr_length = I2C_ADDR_BIT_LEN_7,.device_address = address,.scl_speed_hz = I2C_CLOCK };
    if (i2c_master_bus_add_device(bus,&config,&device) != ESP_OK) return UEX_WRONG;
    const int wait = WAIT_MS + (outCount + inCount) / 8;                            // It takes 0.09ms for each byte
    const esp_err_t e = (inCount == 0) ? i2c_master_transmit(device,out,outCount,wait)
                      : (outCount == 0) ? i2c_master_receive(device,in,inCount,wait)
                      : i2c_master_transmit_receive(device,out,outCount,in,inCount,wait);
    i2c_master_bus_rm_device(device);
    return (e == ESP_OK) ? UEX_OKAY : UEX_NO_ANSWER;
}

/**
 * @brief      Send bytes by SPI, with the select pin low. As many come back.
 */
UEXRESULT UEXSPI(int hertz,int mode,uint8_t *data,int count) {
    static int nowHertz = 0,nowMode = 0;
    if (hertz < 10000 || hertz > 40000000 || mode < 0 || mode > 3 || count < 1 || count > UEX_MOST) return UEX_WRONG;
    if (!_Take(7,10,SPI)) return UEX_IN_USE;
    if (!hasSPI) {
        const spi_bus_config_t config = { .mosi_io_num = pins[8],.miso_io_num = pins[7],.sclk_io_num = pins[9],.quadwp_io_num = -1,.quadhd_io_num = -1,
                                          .max_transfer_sz = SOME };
        const esp_err_t e = spi_bus_initialize(SPI2_HOST,&config,SPI_DMA_CH_AUTO);
        if (e != ESP_OK) { LOG("SPI can't be started : %s, %d free",esp_err_to_name(e),(int)heap_caps_get_largest_free_block(MALLOC_CAP_DMA | MALLOC_CAP_INTERNAL));return UEX_WRONG; }
        hasSPI = true;
    }
    if (spi == NULL || hertz != nowHertz || mode != nowMode) {
        if (spi != NULL) spi_bus_remove_device(spi);
        spi = NULL;
        const spi_device_interface_config_t config = { .mode = mode,.clock_speed_hz = hertz,.spics_io_num = pins[10],.queue_size = 1 };
        const esp_err_t e = spi_bus_add_device(SPI2_HOST,&config,&spi);
        if (e != ESP_OK) { LOG("SPI can't be set up : %s",esp_err_to_name(e));return UEX_WRONG; }
        nowHertz = hertz;nowMode = mode;
    }
    esp_err_t e = spi_device_acquire_bus(spi,portMAX_DELAY);                        // So that the select can stay low between the pieces
    for (int at = 0;at < count && e == ESP_OK;at += SOME) {
        const int n = (count - at < SOME) ? count - at : SOME;
        memcpy(buffer,data + at,n);
        spi_transaction_t t = { .flags = (at + n < count) ? SPI_TRANS_CS_KEEP_ACTIVE : 0,.length = n * 8,.tx_buffer = buffer,.rx_buffer = buffer };
        e = spi_device_transmit(spi,&t);
        memcpy(data + at,buffer,n);
    }
    spi_device_release_bus(spi);
    if (e != ESP_OK) { LOG("SPI : %s",esp_err_to_name(e));return UEX_WRONG; }
    return UEX_OKAY;
}

UEXRESULT UEXPin(int pin,UEXPIN what,int *level) {
    if (pin < FIRST || pin > LAST) return UEX_WRONG;
    if (owners[pin] == FREE) gpio_reset_pin(pins[pin]);
    if (!_Take(pin,pin,ALONE)) return UEX_IN_USE;
    if (what == UEX_LOW || what == UEX_HIGH) {
        gpio_set_level(pins[pin],what == UEX_HIGH);
        gpio_set_direction(pins[pin],GPIO_MODE_INPUT_OUTPUT);
    } else {
        gpio_set_direction(pins[pin],GPIO_MODE_INPUT);
        gpio_set_pull_mode(pins[pin],(what == UEX_READ_PULLED_UP) ? GPIO_PULLUP_ONLY : GPIO_FLOATING);
        esp_rom_delay_us(5);                                                        // Long enough for it to be pulled up
    }
    *level = gpio_get_level(pins[pin]);
    return UEX_OKAY;
}
