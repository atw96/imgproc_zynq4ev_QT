#include "hal.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>

#ifndef _WIN32
#include <unistd.h>
#include <sys/stat.h>
#endif

#define SRC_W 1920
#define SRC_H 1080
#define SUB_W 320
#define SUB_H 180
#define NET 320

static uint32_t page_base(uint32_t done)
{
	if (done == 1u)
		return HAL_FB_PAGE1;
	if (done == 2u)
		return HAL_FB_PAGE2;
	return HAL_FB_PAGE0;
}

static uint32_t read_status(void)
{
	return Hal_Read32(0xA0000214u);
}

/* Aligned 32-bit loads only; reserved DDR is non-cacheable. */
static int grab_letterbox(uint8_t *rgb320)
{
	uint32_t st0 = read_status();
	uint32_t wr = (st0 >> 30) & 3u;
	uint32_t done = (wr + 2u) % 3u;
	uint32_t frm0 = st0 & 0xFFFFu;
	uint8_t *fb = (uint8_t *)Hal_MapPhys(page_base(done), HAL_FRAME_BYTES);
	int x, y, i;
	if (!fb)
		return -1;
	memset(rgb320, 114, (size_t)NET * NET * 3u);
	for (y = 0; y < SUB_H; y++) {
		int sy = y * 6;
		const uint32_t *row = (const uint32_t *)(fb + (size_t)sy * SRC_W * 4u);
		uint8_t *dst = rgb320 + ((y + (NET - SUB_H) / 2) * NET) * 3;
		for (x = 0; x < SUB_W; x++) {
			uint32_t p = row[x * 6];
			dst[x * 3 + 0] = (uint8_t)((p >> 16) & 0xFFu);
			dst[x * 3 + 1] = (uint8_t)((p >> 8) & 0xFFu);
			dst[x * 3 + 2] = (uint8_t)(p & 0xFFu);
		}
	}
	{
		uint32_t st1 = read_status();
		uint32_t frm1 = st1 & 0xFFFFu;
		if ((frm1 > frm0 ? frm1 - frm0 : frm0 - frm1) >= 2u)
			return 1; /* stale */
	}
	(void)i;
	return 0;
}

/* Fallback blob: bright connected region on the letterboxed 320x320 image. */
static int blob_detect(const uint8_t *rgb, int *x0, int *y0, int *x1, int *y1, unsigned *score)
{
	int x, y;
	int minx = NET, miny = NET, maxx = 0, maxy = 0, n = 0;
	unsigned sum = 0;
	for (y = 0; y < NET; y++) {
		for (x = 0; x < NET; x++) {
			const uint8_t *p = rgb + (y * NET + x) * 3;
			unsigned v = (unsigned)p[0] + p[1] + p[2];
			sum += v;
			if (v > 420u) {
				if (x < minx) minx = x;
				if (y < miny) miny = y;
				if (x > maxx) maxx = x;
				if (y > maxy) maxy = y;
				n++;
			}
		}
	}
	*score = sum / (NET * NET);
	if (n < 40)
		return 0;
	*x0 = minx * SRC_W / NET;
	*y0 = miny * SRC_H / NET;
	*x1 = maxx * SRC_W / NET;
	*y1 = maxy * SRC_H / NET;
	return 1;
}

static void write_boxes(int has, int x0, int y0, int x1, int y1, unsigned score, double ms)
{
	FILE *f;
#ifndef _WIN32
	mkdir("/tmp", 0755);
#endif
	f = fopen("/tmp/imgproc_boxes.json", "w");
	if (!f)
		f = fopen("imgproc_boxes.json", "w");
	if (!f)
		return;
	if (has)
		fprintf(f, "{\"ms\":%.2f,\"boxes\":[{\"cls\":\"物体\",\"score\":%u,\"xyxy\":[%d,%d,%d,%d]}]}\n",
			ms, score, x0, y0, x1, y1);
	else
		fprintf(f, "{\"ms\":%.2f,\"boxes\":[]}\n", ms);
	fclose(f);
}

int main(int argc, char **argv)
{
	int sim = 0;
	int once = 0;
	int i;
	uint8_t *rgb;
	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--sim"))
			sim = 1;
		if (!strcmp(argv[i], "--once"))
			once = 1;
	}
	if (Hal_Init(sim) != 0)
		return 1;
	rgb = (uint8_t *)malloc((size_t)NET * NET * 3u);
	if (!rgb) {
		Hal_Fini();
		return 1;
	}
	printf("imgproc-detect start sim=%d\n", sim);
	fflush(stdout);
	do {
		clock_t t0 = clock();
		int rc = grab_letterbox(rgb);
		int x0 = 0, y0 = 0, x1 = 0, y1 = 0, has = 0;
		unsigned score = 0;
		double ms;
		if (rc < 0) {
			fprintf(stderr, "map frame failed\n");
			free(rgb);
			Hal_Fini();
			return 1;
		}
		if (rc == 0)
			has = blob_detect(rgb, &x0, &y0, &x1, &y1, &score);
		ms = 1000.0 * (double)(clock() - t0) / (double)CLOCKS_PER_SEC;
		write_boxes(has, x0, y0, x1, y1, score, ms);
		printf("detect rc=%d boxes=%d energy=%u ms=%.2f\n", rc, has, score, ms);
		fflush(stdout);
#ifndef _WIN32
		if (!once && !sim)
			usleep(200000);
#endif
	} while (!once && !sim);
	free(rgb);
	Hal_Fini();
	return 0;
}
