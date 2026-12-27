#include "adv7511_pl.h"
#include "hal.h"
#include "xil_printf.h"
#include "xil_types.h"
#include "sleep.h"

#define ADV7511_ADDR 0x39U

static const u8 adv7511_init_data[][2] = {
	{0x41, 0x00}, {0x98, 0x03}, {0x9a, 0xe0}, {0x9c, 0x30},
	{0x9d, 0x61}, {0xa2, 0xa4}, {0xa3, 0xa4}, {0xe0, 0xd0},
	{0xf9, 0x00}, {0x55, 0x12}, {0x15, 0x00}, {0x16, 0x00},
	{0xd0, 0x3c}, {0xaf, 0x04}, {0x4c, 0x04}, {0x40, 0x00},
	{0xd6, 0xC0}, {0xff, 0xff}
};

static int adv_write(u8 reg, u8 val)
{
	u8 buf[2] = { reg, val };
	if (Hal_IsSim())
		return XST_SUCCESS;
	return Hal_I2cWrite(1, ADV7511_ADDR, buf, 2) == 0 ? XST_SUCCESS : XST_FAILURE;
}

static int adv_read(u8 reg, u8 *val)
{
	if (Hal_IsSim()) {
		*val = 0x40;
		return XST_SUCCESS;
	}
	return Hal_I2cWriteRead(1, ADV7511_ADDR, &reg, 1, val, 1) == 0 ?
	       XST_SUCCESS : XST_FAILURE;
}

int Adv7511_Init(void)
{
	unsigned i;
	u8 hpd = 0;
	for (i = 0;; i++) {
		if (adv7511_init_data[i][0] == 0xff && adv7511_init_data[i][1] == 0xff)
			break;
		if (adv_write(adv7511_init_data[i][0], adv7511_init_data[i][1]) != XST_SUCCESS) {
			xil_printf("[HDMI] ADV7511 write 0x%02X failed\r\n",
				   adv7511_init_data[i][0]);
			return XST_FAILURE;
		}
	}
	if (adv_read(0x42, &hpd) == XST_SUCCESS)
		xil_printf("[HDMI] ADV7511 HPD=%u (reg42=0x%02X)\r\n",
			   (hpd & 0x40U) ? 1U : 0U, hpd);
	return XST_SUCCESS;
}

int Adv7511_Hpd(void)
{
	u8 hpd = 0;
	if (adv_read(0x42, &hpd) != XST_SUCCESS)
		return 0;
	return (hpd & 0x40U) ? 1 : 0;
}
