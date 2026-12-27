#include "hal.h"
#include "params.h"
#include "cli.h"
#include <stdio.h>
#include <string.h>

int main(void)
{
	char v[64];
	char reply[256];
	if (Hal_Init(1) != 0)
		return 1;
	fprintf(stderr, "step init\n");
	Params_ResetDefaults();
	fprintf(stderr, "step defaults\n");
	if (Params_Get("exp.lines", v, sizeof(v)) || strcmp(v, "1770")) {
		fprintf(stderr, "default exp.lines %s\n", v);
		return 1;
	}
	fprintf(stderr, "step get default\n");
	if (Params_Set("exp.lines", "1800") != 0)
		return 1;
	fprintf(stderr, "step set 1800\n");
	if (Params_Set("exp.lines", "99999") != -3) {
		fprintf(stderr, "range check failed\n");
		return 1;
	}
	fprintf(stderr, "step range\n");
	DaemonCli_HandleLine("get exp.lines", reply, sizeof(reply));
	if (strncmp(reply, "OK", 2)) {
		fprintf(stderr, "cli get: %s\n", reply);
		return 1;
	}
	DaemonCli_HandleLine("set color.sat 99999", reply, sizeof(reply));
	if (strncmp(reply, "ERR", 3)) {
		fprintf(stderr, "cli range: %s\n", reply);
		return 1;
	}
	DaemonCli_HandleLine("preg 0x08 1", reply, sizeof(reply));
	if (strncmp(reply, "ERR", 3)) {
		fprintf(stderr, "hang guard: %s\n", reply);
		return 1;
	}
	printf("test_params PASS\n");
	Hal_Fini();
	return 0;
}
