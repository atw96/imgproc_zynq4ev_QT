#ifndef IMGPROC_CLI_H
#define IMGPROC_CLI_H
void DaemonCli_Init(void);
void DaemonCli_Poll(void);
void DaemonCli_HandleLine(char *line, char *reply, int replyn);
void DaemonCli_Emit(const char *s);
#endif
