#define _GNU_SOURCE
#include "hal.h"
#include "params.h"
#include "cli.h"
#include "pl_iic_ov5640.h"
#include "ov5640_sensor.h"
#include "pl_isp.h"
#include "adv7511_pl.h"
#include "hdmi_vdma.h"
#include "xil_printf.h"
#include "xil_io.h"
#include "sleep.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#ifndef _WIN32
#include <sys/select.h>
#endif

#ifndef _WIN32
#include <sched.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <fcntl.h>
#endif

static volatile int g_run = 1;
static int g_sim;
static int g_sock = -1;
static int g_client = -1;

static void on_sig(int s) { (void)s; g_run = 0; }

static int camera_bringup(void)
{
	int attempt;
	for (attempt = 1; attempt <= 3; attempt++) {
		int st = (attempt == 3) ? Ov5640_PowerOn_AltPolarity() : Ov5640_PowerOn();
		if (st != 0)
			continue;
		sleep(1);
		if (Ov5640_Probe() == 0 && Ov5640_SensorInit() == 0)
			return 1;
	}
	return 0;
}

static void sock_init(void)
{
#ifndef _WIN32
	struct sockaddr_un addr;
	unlink("/run/imgprocd.sock");
	g_sock = socket(AF_UNIX, SOCK_STREAM, 0);
	if (g_sock < 0)
		return;
	memset(&addr, 0, sizeof(addr));
	addr.sun_family = AF_UNIX;
	strncpy(addr.sun_path, "/run/imgprocd.sock", sizeof(addr.sun_path) - 1);
	if (bind(g_sock, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
		close(g_sock);
		g_sock = -1;
		return;
	}
	listen(g_sock, 2);
	fcntl(g_sock, F_SETFL, O_NONBLOCK);
#endif
}

static void sock_poll(void)
{
#ifndef _WIN32
	char buf[256];
	int n;
	if (g_sock < 0)
		return;
	if (g_client < 0) {
		g_client = accept(g_sock, NULL, NULL);
		if (g_client >= 0)
			fcntl(g_client, F_SETFL, O_NONBLOCK);
	}
	if (g_client < 0)
		return;
	n = (int)read(g_client, buf, sizeof(buf) - 1);
	if (n == 0) {
		close(g_client);
		g_client = -1;
		return;
	}
	if (n > 0) {
		char reply[512];
		buf[n] = 0;
		if (buf[n - 1] == '\n')
			buf[n - 1] = 0;
		DaemonCli_HandleLine(buf, reply, (int)sizeof(reply));
		write(g_client, reply, strlen(reply));
		write(g_client, "\n", 1);
	}
#endif
}

static void osd_vdma_start(void)
{
	/* park one 1920x1080 ARGB frame at 0x71000000 */
	Xil_Out32(0xA0070000U + 0x00, 0x4);
	usleep(1000);
	Xil_Out32(0xA0070000U + 0x00, 0x1);
	Xil_Out32(0xA0070000U + 0x5C, 0x71000000U);
	Xil_Out32(0xA0070000U + 0x58, 1920 * 4);
	Xil_Out32(0xA0070000U + 0x54, 1920 * 4);
	Xil_Out32(0xA0070000U + 0x50, 1080);
}

int main(int argc, char **argv)
{
	int cam_ok = 0;
	int i;
	const char *uart = "/dev/ttyUL0";

	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--sim"))
			g_sim = 1;
		else if (!strcmp(argv[i], "--uart") && i + 1 < argc)
			uart = argv[++i];
	}

	signal(SIGINT, on_sig);
	signal(SIGTERM, on_sig);

	if (Hal_Init(g_sim) != 0) {
		fprintf(stderr, "HAL init failed\n");
		return 1;
	}
	if (!g_sim)
		Hal_UartOpen(uart);

#ifndef _WIN32
	if (!g_sim) {
		struct sched_param sp;
		cpu_set_t set;
		sp.sched_priority = 20;
		sched_setscheduler(0, SCHED_FIFO, &sp);
		CPU_ZERO(&set);
		CPU_SET(0, &set);
		sched_setaffinity(0, sizeof(set), &set);
	}
#endif

	xil_printf("==== imgprocd %s ====\r\n", g_sim ? "sim" : "board");
	PlIic_Init();
	if (!g_sim)
		cam_ok = camera_bringup();
	else
		cam_ok = 1;
	PlIsp_Init();
	PlIsp_LoadGammaLut();
	PlIsp_SetBlackLevel(0);
	PlIsp_SetLsc(0, 960, 540, 1, 1, 1, 12);
	PlIsp_LoadCcmCal();
	PlIsp_SetWbGains(1045, 1024, 1140);
	PlIsp_AwbSetTarget(1200, 944);
	PlIsp_AwbMode(0);
	PlIsp_AeSetTarget(112, 100);
	PlIsp_SetBayerPhase(2);
	PlIsp_SetDbgSrc(PL_DBG_SRC_BILAT);
	if (cam_ok)
		Ov5640_SetManualExposure(1770, 280);
	Params_ResetDefaults();
	if (!g_sim) {
		Adv7511_Init();
		HdmiVdma_Start();
		osd_vdma_start();
		/* Keep blend off until UI writes the first transparent frame.
		 * Do not clear it later if UI already enabled overlay. */
		if ((Xil_In32(0xA0090000U) & 1u) == 0u)
			Xil_Out32(0xA0090000U, 0);
	}
	DaemonCli_Init();
	sock_init();
	xil_printf("[INIT] done camera_ok=%d\r\n", cam_ok);

	while (g_run) {
		if (g_sim) {
			char line[160];
#ifndef _WIN32
			fd_set rfds;
			struct timeval tv;
			FD_ZERO(&rfds);
			FD_SET(0, &rfds);
			tv.tv_sec = 0;
			tv.tv_usec = 20000;
			if (select(1, &rfds, NULL, NULL, &tv) > 0 && fgets(line, sizeof(line), stdin)) {
#else
			if (fgets(line, sizeof(line), stdin)) {
#endif
				char reply[512];
				char *nl = strchr(line, '\n');
				if (nl)
					*nl = 0;
				DaemonCli_HandleLine(line, reply, (int)sizeof(reply));
				printf("%s\n", reply);
				fflush(stdout);
			}
			sock_poll();
		} else {
			Hdmi_Service();
			DaemonCli_Poll();
			sock_poll();
			usleep(2000);
		}
	}
	Hal_Fini();
	return 0;
}
