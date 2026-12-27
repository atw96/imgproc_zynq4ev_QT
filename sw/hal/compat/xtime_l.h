#ifndef XTIME_L_H
#define XTIME_L_H
#include "xil_types.h"
#ifdef _WIN32
#include <windows.h>
#define COUNTS_PER_SECOND 10000000ULL
static inline void XTime_GetTime(u64 *t)
{
	FILETIME ft;
	ULARGE_INTEGER u;
	GetSystemTimeAsFileTime(&ft);
	u.LowPart = ft.dwLowDateTime;
	u.HighPart = ft.dwHighDateTime;
	*t = u.QuadPart;
}
#else
#include <time.h>
#define COUNTS_PER_SECOND 1000000000ULL
static inline void XTime_GetTime(u64 *t)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	*t = (u64)ts.tv_sec * 1000000000ULL + (u64)ts.tv_nsec;
}
#endif
typedef u64 XTime;
#endif
