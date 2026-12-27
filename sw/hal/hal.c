#include "hal.h"
#include "xil_io.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

#ifdef _WIN32
#include <windows.h>
#else
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/ioctl.h>
#include <linux/i2c-dev.h>
#include <termios.h>
#endif

#define MAP_ISP   0xA0000000u
#define MAP_GPIO  0xA0020000u
#define MAP_VDMA  0xA0050000u
#define MAP_OSD   0xA0070000u
#define MAP_BLEND 0xA0090000u

static int g_sim;
static int g_memfd = -1;
static int g_i2cfd[2] = { -1, -1 };
static int g_uartfd = -1;

static uint8_t *g_isp;
static uint8_t *g_gpio;
static uint8_t *g_vdma;
static uint8_t *g_osd;
static uint8_t *g_blend;
static uint8_t *g_fb;
static uint8_t *g_bars;
static uint8_t *g_osd_fb;

static uint8_t g_sim_isp[0x1000];
static uint8_t g_sim_gpio[0x1000];
static uint8_t g_sim_vdma[0x10000];
static uint8_t g_sim_osd[0x20000];
static uint8_t g_sim_fb[0x1800000];
static uint8_t g_sim_bars[0x800000];
static uint8_t g_sim_osd_fb[0x800000];

static uint8_t *map_region(uint32_t phys, size_t len, uint8_t *simbuf)
{
	if (g_sim)
		return simbuf;
#ifdef _WIN32
	(void)phys;
	(void)len;
	return simbuf;
#else
	void *p = mmap(NULL, len, PROT_READ | PROT_WRITE, MAP_SHARED, g_memfd, (off_t)phys);
	if (p == MAP_FAILED) {
		fprintf(stderr, "mmap 0x%08X failed: %s\n", phys, strerror(errno));
		return NULL;
	}
	return (uint8_t *)p;
#endif
}

static uint8_t *resolve(uint32_t addr, uint32_t *off)
{
	if (addr >= MAP_ISP && addr < MAP_ISP + 0x1000u) {
		*off = addr - MAP_ISP;
		return g_isp;
	}
	if (addr >= MAP_GPIO && addr < MAP_GPIO + 0x1000u) {
		*off = addr - MAP_GPIO;
		return g_gpio;
	}
	if (addr >= MAP_VDMA && addr < MAP_VDMA + 0x10000u) {
		*off = addr - MAP_VDMA;
		return g_vdma;
	}
	if (addr >= MAP_OSD && addr < MAP_OSD + 0x30000u) {
		*off = addr - MAP_OSD;
		return g_osd;
	}
	if (addr >= HAL_FB_PAGE0 && addr < HAL_FB_PAGE0 + 0x1800000u) {
		*off = addr - HAL_FB_PAGE0;
		return g_fb;
	}
	if (addr >= HAL_FB_BARS && addr < HAL_FB_BARS + 0x800000u) {
		*off = addr - HAL_FB_BARS;
		return g_bars;
	}
	if (addr >= HAL_FB_OSD && addr < HAL_FB_OSD + 0x800000u) {
		*off = addr - HAL_FB_OSD;
		return g_osd_fb;
	}
	return NULL;
}

int Hal_IsSim(void) { return g_sim; }

int Hal_Init(int sim)
{
	g_sim = sim;
#ifndef _WIN32
	if (!g_sim) {
		g_memfd = open("/dev/mem", O_RDWR | O_SYNC);
		if (g_memfd < 0) {
			perror("/dev/mem");
			return -1;
		}
		g_i2cfd[0] = open("/dev/i2c-0", O_RDWR);
		g_i2cfd[1] = open("/dev/i2c-1", O_RDWR);
	}
#endif
	g_isp = map_region(MAP_ISP, 0x1000, g_sim_isp);
	g_gpio = map_region(MAP_GPIO, 0x1000, g_sim_gpio);
	g_vdma = map_region(MAP_VDMA, 0x10000, g_sim_vdma);
	g_osd = map_region(MAP_OSD, 0x30000, g_sim_osd);
	g_fb = map_region(HAL_FB_PAGE0, 0x1800000, g_sim_fb);
	g_bars = map_region(HAL_FB_BARS, 0x800000, g_sim_bars);
	g_osd_fb = map_region(HAL_FB_OSD, 0x800000, g_sim_osd_fb);
	if (!g_isp || !g_gpio || !g_vdma || !g_osd || !g_fb || !g_bars || !g_osd_fb)
		return -1;
	if (g_sim) {
		memset(g_sim_isp, 0, sizeof(g_sim_isp));
		*(uint32_t *)(g_sim_isp + 0x208) = 0xA11A0001u;
		*(uint32_t *)(g_sim_isp + 0x214) = 0;
		*(uint32_t *)(g_sim_isp + 0x220) = (1080u << 16) | 1920u;
		g_blend = g_sim_osd + 0x20000;
		*(uint32_t *)(g_blend + 0x08) = 0x4F534431u;
	} else {
		g_blend = g_osd + (MAP_BLEND - MAP_OSD);
	}
	return 0;
}

void Hal_Fini(void)
{
#ifndef _WIN32
	if (g_memfd >= 0)
		close(g_memfd);
	if (g_i2cfd[0] >= 0)
		close(g_i2cfd[0]);
	if (g_i2cfd[1] >= 0)
		close(g_i2cfd[1]);
	Hal_UartClose();
#endif
}

uint32_t Hal_Read32(uint32_t addr)
{
	uint32_t off = 0;
	uint8_t *base;
	if (addr & 3u)
		return 0xFFFFFFFFu;
	base = resolve(addr, &off);
	if (!base)
		return 0xFFFFFFFFu;
	return *(volatile uint32_t *)(base + off);
}

int Hal_Write32(uint32_t addr, uint32_t val)
{
	uint32_t off = 0;
	uint8_t *base;
	if (addr == HAL_ISP_HANG) {
		fprintf(stderr, "HAL blocked write to 0xA0000008\n");
		return -1;
	}
	if (addr & 3u)
		return -1;
	base = resolve(addr, &off);
	if (!base)
		return -1;
	*(volatile uint32_t *)(base + off) = val;
	return 0;
}

u32 Xil_In32(UINTPTR addr)
{
	return Hal_Read32((uint32_t)addr);
}

void Xil_Out32(UINTPTR addr, u32 val)
{
	(void)Hal_Write32((uint32_t)addr, val);
}

void *Hal_MapPhys(uint32_t phys, size_t len)
{
	uint32_t off = 0;
	uint8_t *base = resolve(phys, &off);
	if (!base)
		return NULL;
	(void)len;
	return base + off;
}

int Hal_I2cWrite(int bus, uint8_t addr7, const uint8_t *buf, int len)
{
	if (g_sim)
		return 0;
#ifndef _WIN32
	if (bus < 0 || bus > 1 || g_i2cfd[bus] < 0)
		return -1;
	if (ioctl(g_i2cfd[bus], I2C_SLAVE, addr7) < 0)
		return -1;
	if (write(g_i2cfd[bus], buf, (size_t)len) != len)
		return -1;
	return 0;
#else
	(void)bus; (void)addr7; (void)buf; (void)len;
	return 0;
#endif
}

int Hal_I2cRead(int bus, uint8_t addr7, uint8_t *buf, int len)
{
	if (g_sim) {
		memset(buf, 0, (size_t)len);
		return 0;
	}
#ifndef _WIN32
	if (bus < 0 || bus > 1 || g_i2cfd[bus] < 0)
		return -1;
	if (ioctl(g_i2cfd[bus], I2C_SLAVE, addr7) < 0)
		return -1;
	if (read(g_i2cfd[bus], buf, (size_t)len) != len)
		return -1;
	return 0;
#else
	(void)bus; (void)addr7; (void)buf; (void)len;
	return 0;
#endif
}

int Hal_I2cWriteRead(int bus, uint8_t addr7, const uint8_t *w, int wn, uint8_t *r, int rn)
{
	if (Hal_I2cWrite(bus, addr7, w, wn) != 0)
		return -1;
	return Hal_I2cRead(bus, addr7, r, rn);
}

int Hal_GpioWrite(uint32_t value)
{
	if (Hal_Write32(MAP_GPIO + 4u, 0) != 0)
		return -1;
	return Hal_Write32(MAP_GPIO + 0u, value & 3u);
}

uint32_t Hal_GpioRead(void)
{
	return Hal_Read32(MAP_GPIO + 0u) & 3u;
}

int Hal_UartOpen(const char *dev)
{
#ifdef _WIN32
	(void)dev;
	return 0;
#else
	struct termios tio;
	g_uartfd = open(dev, O_RDWR | O_NOCTTY | O_NONBLOCK);
	if (g_uartfd < 0)
		return -1;
	tcgetattr(g_uartfd, &tio);
	cfmakeraw(&tio);
	cfsetispeed(&tio, B115200);
	cfsetospeed(&tio, B115200);
	tio.c_cflag |= (CLOCAL | CREAD);
	tcsetattr(g_uartfd, TCSANOW, &tio);
	return 0;
#endif
}

int Hal_UartRead(char *buf, int n)
{
#ifdef _WIN32
	(void)buf; (void)n;
	return 0;
#else
	int r;
	if (g_uartfd < 0)
		return 0;
	r = (int)read(g_uartfd, buf, (size_t)n);
	return r < 0 ? 0 : r;
#endif
}

int Hal_UartWrite(const char *buf, int n)
{
#ifdef _WIN32
	fwrite(buf, 1, (size_t)n, stdout);
	return n;
#else
	if (g_uartfd < 0) {
		fwrite(buf, 1, (size_t)n, stdout);
		return n;
	}
	return (int)write(g_uartfd, buf, (size_t)n);
#endif
}

void Hal_UartClose(void)
{
#ifndef _WIN32
	if (g_uartfd >= 0) {
		close(g_uartfd);
		g_uartfd = -1;
	}
#endif
}
