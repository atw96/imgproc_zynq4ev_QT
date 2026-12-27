#include "pl_iic_ov5640.h"
#include "hal.h"
#include "xil_printf.h"
#include "sleep.h"

#define OV5640_ADDR_7BIT 0x3CU

int PlIic_Init(void)
{
	return XST_SUCCESS;
}

int Ov5640_PowerOn(void)
{
	Hal_GpioWrite(0x1u);
	sleep(1);
	Hal_GpioWrite(0x3u);
	sleep(1);
	xil_printf("OV5640 GPIO: CAM_GPIO reset done DATA=0x%X\r\n",
		   (unsigned)Hal_GpioRead());
	return XST_SUCCESS;
}

int Ov5640_PowerOn_AltPolarity(void)
{
	Hal_GpioWrite(0x3u);
	sleep(1);
	Hal_GpioWrite(0x1u);
	sleep(2);
	xil_printf("OV5640 GPIO: ALT CAM_GPIO held LOW DATA=0x%X\r\n",
		   (unsigned)Hal_GpioRead());
	return XST_SUCCESS;
}

void Ov5640_I2cBusScan(void)
{
	uint8_t dummy = 0;
	unsigned addr;
	int found = 0;
	xil_printf("--- I2C bus scan (7-bit addr) ---\r\n");
	for (addr = 0x08U; addr <= 0x77U; addr++) {
		if (Hal_I2cWrite(0, (uint8_t)addr, &dummy, 1) == 0) {
			xil_printf("  ACK at 0x%02X\r\n", addr);
			found++;
		}
		usleep(200);
	}
	if (!found)
		xil_printf("  (no device ACK on SCL/SDA)\r\n");
	xil_printf("--- scan done ---\r\n");
}

int Ov5640_WriteReg(u16 reg_addr, u8 data)
{
	u8 buf[3];
	buf[0] = (u8)(reg_addr >> 8);
	buf[1] = (u8)(reg_addr & 0xFFU);
	buf[2] = data;
	return Hal_I2cWrite(0, OV5640_ADDR_7BIT, buf, 3) == 0 ? XST_SUCCESS : XST_FAILURE;
}

int Ov5640_ReadReg(u16 reg_addr, u8 *data)
{
	u8 addr[2];
	if (!data)
		return XST_FAILURE;
	addr[0] = (u8)(reg_addr >> 8);
	addr[1] = (u8)(reg_addr & 0xFFU);
	if (Hal_IsSim()) {
		if (reg_addr == 0x300A)
			*data = 0x56;
		else if (reg_addr == 0x300B)
			*data = 0x40;
		else
			*data = 0;
		return XST_SUCCESS;
	}
	return Hal_I2cWriteRead(0, OV5640_ADDR_7BIT, addr, 2, data, 1) == 0 ?
	       XST_SUCCESS : XST_FAILURE;
}

int Ov5640_Probe(void)
{
	u8 hi, lo;
	if (Ov5640_ReadReg(0x300AU, &hi) != XST_SUCCESS)
		return XST_FAILURE;
	if (Ov5640_ReadReg(0x300BU, &lo) != XST_SUCCESS)
		return XST_FAILURE;
	xil_printf("OV5640 ID: 0x%02X 0x%02X (expect 0x56 0x40)\r\n", hi, lo);
	return (hi == 0x56U && lo == 0x40U) ? XST_SUCCESS : XST_FAILURE;
}
