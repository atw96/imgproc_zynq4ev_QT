#ifndef IMGPROC_HAL_H
#define IMGPROC_HAL_H
#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define HAL_FB_PAGE0   0x60000000u
#define HAL_FB_PAGE1   0x607E9000u
#define HAL_FB_PAGE2   0x60FD2000u
#define HAL_FB_BARS    0x70000000u
#define HAL_FB_OSD     0x71000000u
#define HAL_FRAME_W    1920
#define HAL_FRAME_H    1080
#define HAL_FRAME_BPP  4
#define HAL_FRAME_BYTES (HAL_FRAME_W * HAL_FRAME_H * HAL_FRAME_BPP)
#define HAL_ISP_HANG   0xA0000008u

int  Hal_Init(int sim);
void Hal_Fini(void);
int  Hal_IsSim(void);
uint32_t Hal_Read32(uint32_t addr);
int  Hal_Write32(uint32_t addr, uint32_t val);
void *Hal_MapPhys(uint32_t phys, size_t len);
int  Hal_I2cWrite(int bus, uint8_t addr7, const uint8_t *buf, int len);
int  Hal_I2cRead(int bus, uint8_t addr7, uint8_t *buf, int len);
int  Hal_I2cWriteRead(int bus, uint8_t addr7, const uint8_t *w, int wn, uint8_t *r, int rn);
int  Hal_GpioWrite(uint32_t value);
uint32_t Hal_GpioRead(void);
int  Hal_UartOpen(const char *dev);
int  Hal_UartRead(char *buf, int n);
int  Hal_UartWrite(const char *buf, int n);
void Hal_UartClose(void);

#ifdef __cplusplus
}
#endif
#endif
