#define _GNU_SOURCE
#include "params.h"
#include "pl_isp.h"
#include "ov5640_sensor.h"
#include "hdmi_vdma.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const ParamDesc k_params[] = {
	{"exp.mode", "camera", "曝光模式", PARAM_ENUM, 0, 1, 0, "manual,auto"},
	{"exp.lines", "camera", "曝光行数", PARAM_INT, 1, 3000, 1770, NULL},
	{"exp.gain", "camera", "增益", PARAM_INT, 16, 1023, 280, NULL},
	{"ae.target", "camera", "AE目标", PARAM_INT, 0, 255, 112, NULL},
	{"wb.mode", "image", "白平衡", PARAM_ENUM, 0, 2, 0, "lock,gray,ref"},
	{"wb.r", "image", "WB R", PARAM_INT, 0, 4095, 1045, NULL},
	{"wb.g", "image", "WB G", PARAM_INT, 0, 4095, 1024, NULL},
	{"wb.b", "image", "WB B", PARAM_INT, 0, 4095, 1140, NULL},
	{"color.sat", "image", "饱和度", PARAM_INT, 0, 4095, 1024, NULL},
	{"color.ccm", "image", "CCM", PARAM_ENUM, 0, 1, 0, "cal,id"},
	{"tone.curve", "image", "曲线", PARAM_ENUM, 0, 3, 0, "22,srgb,fit,off"},
	{"black.level", "image", "黑电平", PARAM_INT, 0, 8191, 0, NULL},
	{"nr.on", "image", "降噪", PARAM_BOOL, 0, 1, 1, NULL},
	{"nr.sigma", "image", "降噪强度", PARAM_INT, 1, 255, 80, NULL},
	{"sharp.on", "image", "锐化", PARAM_BOOL, 0, 1, 1, NULL},
	{"sharp.gain", "image", "锐化增益", PARAM_INT, 0, 4095, 1024, NULL},
	{"lsc.on", "image", "镜头校正", PARAM_BOOL, 0, 1, 0, NULL},
	{"eng.src", "eng", "数据源", PARAM_ENUM, 0, 3, 0, "bilat,mipi,pat,pre"},
	{"eng.bayer", "eng", "Bayer相位", PARAM_INT, 0, 3, 2, NULL},
	{"eng.bars", "eng", "彩条", PARAM_BOOL, 0, 1, 0, NULL},
};

static int g_val[32];
static int g_n = (int)(sizeof(k_params) / sizeof(k_params[0]));

int Params_Count(void) { return g_n; }
const ParamDesc *Params_Desc(int i) { return (i >= 0 && i < g_n) ? &k_params[i] : NULL; }

const ParamDesc *Params_Find(const char *id)
{
	int i;
	for (i = 0; i < g_n; i++)
		if (!strcmp(k_params[i].id, id))
			return &k_params[i];
	return NULL;
}

static int idx_of(const char *id)
{
	int i;
	for (i = 0; i < g_n; i++)
		if (!strcmp(k_params[i].id, id))
			return i;
	return -1;
}

static int parse_enum(const ParamDesc *d, const char *value, int *out)
{
	char buf[64];
	char *tok, *save = NULL;
	int i = 0;
	char *end = NULL;
	long n = strtol(value, &end, 0);
	if (end && *end == '\0') {
		*out = (int)n;
		return 0;
	}
	strncpy(buf, d->enums ? d->enums : "", sizeof(buf) - 1);
	buf[sizeof(buf) - 1] = 0;
	tok = strtok_r(buf, ",", &save);
	while (tok) {
		if (!strcmp(tok, value)) {
			*out = i;
			return 0;
		}
		i++;
		tok = strtok_r(NULL, ",", &save);
	}
	return -1;
}

static void apply_one(int i)
{
	const ParamDesc *d = &k_params[i];
	int v = g_val[i];
	if (!strcmp(d->id, "exp.mode")) {
		if (v == 0)
			Ov5640_SetManualExposure((u32)g_val[idx_of("exp.lines")],
						 (u16)g_val[idx_of("exp.gain")]);
		else
			Ov5640_SetAutoExposure(1);
	} else if (!strcmp(d->id, "exp.lines") || !strcmp(d->id, "exp.gain")) {
		if (g_val[idx_of("exp.mode")] == 0)
			Ov5640_SetManualExposure((u32)g_val[idx_of("exp.lines")],
						 (u16)g_val[idx_of("exp.gain")]);
	} else if (!strcmp(d->id, "ae.target")) {
		PlIsp_AeSetTarget((u8)v, 100);
	} else if (!strcmp(d->id, "wb.mode")) {
		PlIsp_AwbMode((u8)v);
	} else if (!strcmp(d->id, "wb.r") || !strcmp(d->id, "wb.g") || !strcmp(d->id, "wb.b")) {
		PlIsp_SetWbGains((u16)g_val[idx_of("wb.r")],
				 (u16)g_val[idx_of("wb.g")],
				 (u16)g_val[idx_of("wb.b")]);
	} else if (!strcmp(d->id, "color.sat")) {
		PlIsp_SetSat((u16)v);
	} else if (!strcmp(d->id, "color.ccm")) {
		if (v == 0)
			PlIsp_LoadCcmCal();
		else
			PlIsp_SetCcmIdentity();
	} else if (!strcmp(d->id, "tone.curve")) {
		if (v == 0)
			PlIsp_LoadGammaLut();
		else if (v == 1)
			PlIsp_LoadGammaSrgb();
		else if (v == 2)
			PlIsp_LoadToneLut();
		else
			PlIsp_LoadGammaIdentity();
	} else if (!strcmp(d->id, "black.level")) {
		PlIsp_SetBlackLevel((u16)v);
	} else if (!strcmp(d->id, "nr.on") || !strcmp(d->id, "sharp.on")) {
		u8 m = PlIsp_GetBypass();
		if (g_val[idx_of("nr.on")])
			m = (u8)(m & ~(1u << 7));
		else
			m = (u8)(m | (1u << 7));
		if (g_val[idx_of("sharp.on")])
			m = (u8)(m & ~(1u << 6));
		else
			m = (u8)(m | (1u << 6));
		PlIsp_SetBypass(m);
	} else if (!strcmp(d->id, "nr.sigma")) {
		PlIsp_LoadBilatSigma((u16)v);
	} else if (!strcmp(d->id, "sharp.gain")) {
		PlIsp_SetEnhGain((u16)v);
	} else if (!strcmp(d->id, "lsc.on")) {
		PlIsp_LscEnable(v);
	} else if (!strcmp(d->id, "eng.src")) {
		PlIsp_SetDbgSrc((u32)v);
	} else if (!strcmp(d->id, "eng.bayer")) {
		PlIsp_SetBayerPhase((u32)v);
	} else if (!strcmp(d->id, "eng.bars")) {
		Hdmi_SetBars(v);
	}
}

int Params_ResetDefaults(void)
{
	int i;
	for (i = 0; i < g_n; i++)
		g_val[i] = k_params[i].defv;
	return 0;
}

void Params_ApplyHardwareDefaults(void)
{
	int i;
	Params_ResetDefaults();
	for (i = 0; i < g_n; i++)
		apply_one(i);
}

int Params_Get(const char *id, char *out, int outn)
{
	int i = idx_of(id);
	const ParamDesc *d;
	if (i < 0)
		return -1;
	d = &k_params[i];
	if (d->type == PARAM_ENUM && d->enums) {
		char buf[64];
		char *tok, *save = NULL;
		int k = 0;
		strncpy(buf, d->enums, sizeof(buf) - 1);
		buf[sizeof(buf) - 1] = 0;
		tok = strtok_r(buf, ",", &save);
		while (tok) {
			if (k == g_val[i]) {
				snprintf(out, (size_t)outn, "%s", tok);
				return 0;
			}
			k++;
			tok = strtok_r(NULL, ",", &save);
		}
	}
	snprintf(out, (size_t)outn, "%d", g_val[i]);
	return 0;
}

int Params_Set(const char *id, const char *value)
{
	int i = idx_of(id);
	const ParamDesc *d;
	int v = 0;
	if (i < 0)
		return -1;
	d = &k_params[i];
	if (d->type == PARAM_ENUM) {
		if (parse_enum(d, value, &v) != 0)
			return -2;
	} else {
		char *end = NULL;
		v = (int)strtol(value, &end, 0);
		if (!end || *end)
			return -2;
	}
	if (v < d->minv || v > d->maxv)
		return -3;
	g_val[i] = v;
	apply_one(i);
	return 0;
}

int Params_Save(const char *path)
{
	char tmp[256];
	FILE *fp;
	int i;
	snprintf(tmp, sizeof(tmp), "%s.tmp", path);
	fp = fopen(tmp, "w");
	if (!fp)
		return -1;
	for (i = 0; i < g_n; i++) {
		char v[64];
		Params_Get(k_params[i].id, v, (int)sizeof(v));
		fprintf(fp, "%s=%s\n", k_params[i].id, v);
	}
	fclose(fp);
	return rename(tmp, path);
}

int Params_Load(const char *path)
{
	FILE *fp = fopen(path, "r");
	char line[128];
	if (!fp) {
		Params_ResetDefaults();
		return -1;
	}
	Params_ResetDefaults();
	while (fgets(line, sizeof(line), fp)) {
		char *eq = strchr(line, '=');
		char *nl;
		if (!eq)
			continue;
		*eq = 0;
		nl = strchr(eq + 1, '\n');
		if (nl)
			*nl = 0;
		Params_Set(line, eq + 1);
	}
	fclose(fp);
	return 0;
}
