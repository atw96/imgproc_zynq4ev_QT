#ifndef XIL_PRINTF_H
#define XIL_PRINTF_H
#include <stdio.h>
#include <stdarg.h>
static inline void xil_printf(const char *fmt, ...)
{
	va_list ap;
	va_start(ap, fmt);
	vfprintf(stdout, fmt, ap);
	va_end(ap);
	fflush(stdout);
}
#endif
