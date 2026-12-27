#define _GNU_SOURCE
#include "cli.h"
#include "params.h"
#include "hal.h"
#include "pl_isp.h"
#include "pl_iic_ov5640.h"
#include "ov5640_sensor.h"
#include "hdmi_vdma.h"
#include "adv7511_pl.h"
#include "xil_io.h"
#include "xil_printf.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define LINE_MAX 160

static char s_line[LINE_MAX];
static int s_llen;
static char s_ui_page[32] = "preview";
static char s_ui_focus[64] = "preview";
static char s_ui_value[64] = "";
static char s_ui_event[80];
static int s_detect_on;
static int s_freeze;

static void ui_push(const char *ev)
{
	strncpy(s_ui_event, ev ? ev : "", sizeof(s_ui_event) - 1);
	s_ui_event[sizeof(s_ui_event) - 1] = 0;
}

static void reply_ok(char *r, int n, const char *msg)
{
	snprintf(r, (size_t)n, "OK %s", msg ? msg : "");
}

static void reply_err(char *r, int n, int code, const char *msg)
{
	snprintf(r, (size_t)n, "ERR %d %s", code, msg);
}

static int eq(const char *a, const char *b) { return strcmp(a, b) == 0; }

static char *tok(char **p)
{
	char *s = *p;
	char *e;
	while (*s && isspace((unsigned char)*s))
		s++;
	if (!*s) {
		*p = s;
		return NULL;
	}
	e = s;
	while (*e && !isspace((unsigned char)*e))
		e++;
	if (*e) {
		*e = 0;
		*p = e + 1;
	} else {
		*p = e;
	}
	return s;
}

void DaemonCli_Emit(const char *s)
{
	Hal_UartWrite(s, (int)strlen(s));
	Hal_UartWrite("\r\n", 2);
}

static void help(char *r, int n)
{
	snprintf(r, (size_t)n,
		 "OK help ver status list get set ui detect freeze capture cfg "
		 "wb ccm exp stats sreg preg bars src phase");
}

void DaemonCli_HandleLine(char *line, char *reply, int replyn)
{
	char local[LINE_MAX];
	char *p;
	char *cmd;
	strncpy(local, line ? line : "", LINE_MAX - 1);
	local[LINE_MAX - 1] = 0;
	p = local;
	cmd = tok(&p);
	char *a, *b, *c;
	reply[0] = 0;
	if (!cmd) {
		snprintf(reply, (size_t)replyn, "OK");
		return;
	}
	for (a = cmd; *a; a++)
		*a = (char)tolower((unsigned char)*a);

	if (eq(cmd, "help") || eq(cmd, "?")) {
		help(reply, replyn);
	} else if (eq(cmd, "ver")) {
		reply_ok(reply, replyn, "fw=qt-ui");
	} else if (eq(cmd, "status")) {
		u32 st = Xil_In32(0xA0000214U);
		snprintf(reply, (size_t)replyn,
			 "OK frm=%u pg=%u bars=%d hpd=%d src=%u phase=%u",
			 (unsigned)(st & 0xFFFFU), (unsigned)((st >> 30) & 3U),
			 Hdmi_GetBars(), Adv7511_Hpd(),
			 (unsigned)PlIsp_GetDbgSrc(), (unsigned)PlIsp_GetBayerPhase());
	} else if (eq(cmd, "list")) {
		int i;
		char buf[512];
		int off = 0;
		a = tok(&p);
		off += snprintf(buf + off, sizeof(buf) - (size_t)off, "OK");
		for (i = 0; i < Params_Count(); i++) {
			const ParamDesc *d = Params_Desc(i);
			char v[64];
			if (a && strcmp(d->group, a))
				continue;
			Params_Get(d->id, v, (int)sizeof(v));
			off += snprintf(buf + off, sizeof(buf) - (size_t)off, " %s=%s", d->id, v);
		}
		snprintf(reply, (size_t)replyn, "%s", buf);
	} else if (eq(cmd, "get")) {
		char v[64];
		a = tok(&p);
		if (!a || Params_Get(a, v, (int)sizeof(v)) != 0)
			reply_err(reply, replyn, 1, "unknown id");
		else
			snprintf(reply, (size_t)replyn, "OK %s=%s", a, v);
	} else if (eq(cmd, "set")) {
		int st;
		a = tok(&p);
		b = tok(&p);
		if (!a || !b) {
			reply_err(reply, replyn, 2, "set <id> <value>");
		} else {
			st = Params_Set(a, b);
			if (st == -1)
				reply_err(reply, replyn, 1, "unknown id");
			else if (st == -3)
				reply_err(reply, replyn, 3, "out of range");
			else if (st != 0)
				reply_err(reply, replyn, 2, "bad value");
			else {
				char v[64];
				Params_Get(a, v, (int)sizeof(v));
				snprintf(reply, (size_t)replyn, "OK %s=%s", a, v);
			}
		}
	} else if (eq(cmd, "ui")) {
		a = tok(&p);
		if (!a) {
			reply_err(reply, replyn, 2, "ui key|goto|state|poll|shot");
		} else if (eq(a, "state")) {
			snprintf(reply, (size_t)replyn,
				 "OK {\"page\":\"%s\",\"focus\":\"%s\",\"value\":\"%s\"}",
				 s_ui_page, s_ui_focus, s_ui_value);
		} else if (eq(a, "goto")) {
			b = tok(&p);
			if (!b)
				reply_err(reply, replyn, 2, "ui goto <page>");
			else {
				char ev[80];
				strncpy(s_ui_page, b, sizeof(s_ui_page) - 1);
				snprintf(ev, sizeof(ev), "goto %s", b);
				ui_push(ev);
				reply_ok(reply, replyn, s_ui_page);
			}
		} else if (eq(a, "key")) {
			b = tok(&p);
			if (!b)
				reply_err(reply, replyn, 2, "ui key ...");
			else {
				char ev[80];
				snprintf(s_ui_focus, sizeof(s_ui_focus), "%s", b);
				snprintf(ev, sizeof(ev), "key %s", b);
				ui_push(ev);
				reply_ok(reply, replyn, b);
				DaemonCli_Emit("@FOCUS ui/key");
			}
		} else if (eq(a, "poll")) {
			if (s_ui_event[0]) {
				reply_ok(reply, replyn, s_ui_event);
				s_ui_event[0] = 0;
			} else {
				reply_ok(reply, replyn, "none");
			}
		} else if (eq(a, "shot")) {
			reply_ok(reply, replyn, "shot queued");
		} else if (eq(a, "focus")) {
			b = tok(&p);
			c = tok(&p);
			if (b)
				strncpy(s_ui_focus, b, sizeof(s_ui_focus) - 1);
			if (c)
				strncpy(s_ui_value, c, sizeof(s_ui_value) - 1);
			reply_ok(reply, replyn, "focus");
		} else {
			reply_err(reply, replyn, 2, "ui key|goto|state|poll|shot");
		}
	} else if (eq(cmd, "detect")) {
		a = tok(&p);
		if (!a || eq(a, "status")) {
			snprintf(reply, (size_t)replyn, "OK detect=%s", s_detect_on ? "on" : "off");
		} else if (eq(a, "on")) {
			s_detect_on = 1;
			reply_ok(reply, replyn, "detect on");
		} else if (eq(a, "off")) {
			s_detect_on = 0;
			reply_ok(reply, replyn, "detect off");
		} else {
			reply_ok(reply, replyn, a);
		}
	} else if (eq(cmd, "freeze")) {
		a = tok(&p);
		s_freeze = (a && eq(a, "on")) ? 1 : 0;
		if (s_freeze)
			Ov5640_WriteReg(0x4202, 0x0F);
		else
			Ov5640_WriteReg(0x4202, 0x00);
		reply_ok(reply, replyn, s_freeze ? "freeze on" : "freeze off");
	} else if (eq(cmd, "capture")) {
		uint32_t st = Hal_Read32(0xA0000214u);
		uint32_t wr = (st >> 30) & 3u;
		uint32_t done = (wr + 2u) % 3u;
		uint32_t base = HAL_FB_PAGE0;
		uint8_t *fb;
		FILE *fp;
		char path[80];
		int y, x;
		if (done == 1u)
			base = HAL_FB_PAGE1;
		else if (done == 2u)
			base = HAL_FB_PAGE2;
		fb = (uint8_t *)Hal_MapPhys(base, HAL_FRAME_BYTES);
		if (!fb) {
			reply_err(reply, replyn, 5, "map");
		} else {
			snprintf(path, sizeof(path), Hal_IsSim() ? "capture.ppm" : "/data/captures/cap.ppm");
			fp = fopen(path, "wb");
			if (!fp) {
				reply_err(reply, replyn, 5, "open");
			} else {
				fprintf(fp, "P6\n1920 1080\n255\n");
				for (y = 0; y < 1080; y++) {
					const uint32_t *row = (const uint32_t *)(fb + (size_t)y * 1920u * 4u);
					for (x = 0; x < 1920; x++) {
						uint32_t p = row[x];
						fputc((int)((p >> 16) & 0xFFu), fp);
						fputc((int)((p >> 8) & 0xFFu), fp);
						fputc((int)(p & 0xFFu), fp);
					}
				}
				fclose(fp);
				reply_ok(reply, replyn, path);
			}
		}
	} else if (eq(cmd, "cfg")) {
		a = tok(&p);
		b = tok(&p);
		if (a && eq(a, "reset")) {
			Params_ApplyHardwareDefaults();
			reply_ok(reply, replyn, "cfg reset");
		} else if (a && eq(a, "save") && b) {
			char path[64];
			snprintf(path, sizeof(path), "/data/preset%s.cfg", b);
			Params_Save(path);
			reply_ok(reply, replyn, "cfg save");
		} else if (a && eq(a, "load") && b) {
			char path[64];
			snprintf(path, sizeof(path), "/data/preset%s.cfg", b);
			if (Params_Load(path) != 0)
				reply_err(reply, replyn, 4, "cfg missing, defaults kept");
			else
				reply_ok(reply, replyn, "cfg load");
		} else {
			reply_err(reply, replyn, 2, "cfg save|load|reset");
		}
	} else if (eq(cmd, "wb")) {
		a = tok(&p); b = tok(&p); c = tok(&p);
		if (!a || !b || !c)
			reply_err(reply, replyn, 2, "wb <r> <g> <b>");
		else {
			Params_Set("wb.r", a);
			Params_Set("wb.g", b);
			Params_Set("wb.b", c);
			reply_ok(reply, replyn, "wb");
		}
	} else if (eq(cmd, "ccm")) {
		a = tok(&p);
		if (a && eq(a, "id")) {
			Params_Set("color.ccm", "id");
			reply_ok(reply, replyn, "ccm id");
		} else {
			Params_Set("color.ccm", "cal");
			reply_ok(reply, replyn, "ccm cal");
		}
	} else if (eq(cmd, "exp")) {
		a = tok(&p); b = tok(&p);
		if (a && eq(a, "auto")) {
			Params_Set("exp.mode", "auto");
			reply_ok(reply, replyn, "exp auto");
		} else if (a && b) {
			Params_Set("exp.mode", "manual");
			Params_Set("exp.lines", a);
			Params_Set("exp.gain", b);
			reply_ok(reply, replyn, "exp");
		} else {
			reply_err(reply, replyn, 2, "exp auto|<lines> <gain>");
		}
	} else if (eq(cmd, "stats")) {
		u32 sr, sg, sb, n, hist;
		PlIsp_ReadStats(&sr, &sg, &sb, &n, &hist);
		snprintf(reply, (size_t)replyn, "OK stats r=%u g=%u b=%u n=%u",
			 (unsigned)sr, (unsigned)sg, (unsigned)sb, (unsigned)n);
	} else if (eq(cmd, "sreg")) {
		a = tok(&p); b = tok(&p);
		if (!a)
			reply_err(reply, replyn, 2, "sreg <addr> [val]");
		else if (!b) {
			u8 v = 0;
			if (Ov5640_ReadReg((u16)strtoul(a, NULL, 0), &v) != 0)
				reply_err(reply, replyn, 5, "sreg read");
			else
				snprintf(reply, (size_t)replyn, "OK sreg 0x%04X = 0x%02X",
					 (unsigned)strtoul(a, NULL, 0), v);
		} else if (Ov5640_WriteReg((u16)strtoul(a, NULL, 0), (u8)strtoul(b, NULL, 0)) != 0) {
			reply_err(reply, replyn, 5, "sreg write");
		} else {
			reply_ok(reply, replyn, "sreg");
		}
	} else if (eq(cmd, "preg")) {
		a = tok(&p); b = tok(&p);
		if (!a)
			reply_err(reply, replyn, 2, "preg <off> [val]");
		else {
			u32 off = (u32)strtoul(a, NULL, 0);
			if (!b)
				snprintf(reply, (size_t)replyn, "OK preg 0x%03X = 0x%08X",
					 (unsigned)off, (unsigned)Xil_In32(0xA0000000U + off));
			else if (off == 0x08U)
				reply_err(reply, replyn, 8, "write 0x08 hangs AXI");
			else {
				Xil_Out32(0xA0000000U + off, (u32)strtoul(b, NULL, 0));
				reply_ok(reply, replyn, "preg");
			}
		}
	} else if (eq(cmd, "bars")) {
		a = tok(&p);
		if (a && eq(a, "off"))
			Params_Set("eng.bars", "0");
		else
			Params_Set("eng.bars", "1");
		reply_ok(reply, replyn, "bars");
	} else if (eq(cmd, "src")) {
		a = tok(&p);
		if (!a || Params_Set("eng.src", a) != 0)
			reply_err(reply, replyn, 2, "src bilat|mipi|pat|pre");
		else
			reply_ok(reply, replyn, "src");
	} else if (eq(cmd, "phase") || eq(cmd, "bayer")) {
		a = tok(&p);
		if (!a || Params_Set("eng.bayer", a) != 0)
			reply_err(reply, replyn, 2, "phase 0-3");
		else
			reply_ok(reply, replyn, "phase");
	} else if (eq(cmd, "awb")) {
		a = tok(&p);
		if (a && (eq(a, "lock") || eq(a, "off")))
			Params_Set("wb.mode", "lock");
		else if (a && eq(a, "gray"))
			Params_Set("wb.mode", "gray");
		else if (a && eq(a, "ref"))
			Params_Set("wb.mode", "ref");
		else
			reply_err(reply, replyn, 2, "awb lock|gray|ref");
		if (!reply[0])
			reply_ok(reply, replyn, "awb");
	} else if (eq(cmd, "sat")) {
		a = tok(&p);
		if (!a || Params_Set("color.sat", a) != 0)
			reply_err(reply, replyn, 3, "sat 0-4095");
		else
			reply_ok(reply, replyn, "sat");
	} else if (eq(cmd, "i2cscan")) {
		Ov5640_I2cBusScan();
		reply_ok(reply, replyn, "i2cscan");
	} else if (eq(cmd, "reinit")) {
		if (Ov5640_PowerOn() == 0 && Ov5640_Probe() == 0 && Ov5640_SensorInit() == 0) {
			Ov5640_SetManualExposure(1770, 280);
			reply_ok(reply, replyn, "reinit");
		} else {
			reply_err(reply, replyn, 6, "camera no response, check FPC and reinit");
		}
	} else {
		reply_err(reply, replyn, 9, "unknown command");
	}
}

void DaemonCli_Init(void)
{
	s_llen = 0;
}

void DaemonCli_Poll(void)
{
	char buf[64];
	int n = Hal_UartRead(buf, (int)sizeof(buf));
	int i;
	for (i = 0; i < n; i++) {
		char ch = buf[i];
		if (ch == '\r' || ch == '\n') {
			char reply[512];
			s_line[s_llen] = 0;
			DaemonCli_HandleLine(s_line, reply, (int)sizeof(reply));
			DaemonCli_Emit(reply);
			s_llen = 0;
		} else if (s_llen < LINE_MAX - 1) {
			s_line[s_llen++] = ch;
		} else {
			s_llen = 0;
			DaemonCli_Emit("ERR 7 line too long");
		}
	}
}

int DaemonCli_DetectOn(void) { return s_detect_on; }
