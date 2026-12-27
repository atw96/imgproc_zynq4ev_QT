#ifndef IMGPROC_PARAMS_H
#define IMGPROC_PARAMS_H

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
	PARAM_ENUM = 0,
	PARAM_INT,
	PARAM_BOOL
} ParamType;

typedef struct {
	const char *id;
	const char *group;
	const char *label_zh;
	ParamType type;
	int minv;
	int maxv;
	int defv;
	const char *enums; /* comma list for enum */
} ParamDesc;

int Params_Count(void);
const ParamDesc *Params_Desc(int i);
const ParamDesc *Params_Find(const char *id);
int Params_Get(const char *id, char *out, int outn);
int Params_Set(const char *id, const char *value);
int Params_ResetDefaults(void);
int Params_Save(const char *path);
int Params_Load(const char *path);
void Params_ApplyHardwareDefaults(void);

#ifdef __cplusplus
}
#endif
#endif
