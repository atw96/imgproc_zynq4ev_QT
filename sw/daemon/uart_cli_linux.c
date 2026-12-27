#include "uart_cli.h"
#include "cli.h"

void UartCli_Init(void) { DaemonCli_Init(); }
void UartCli_Poll(void) { DaemonCli_Poll(); }
void UartCli_Redraw(void) {}
