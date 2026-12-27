#ifndef XIL_CACHE_H
#define XIL_CACHE_H
#include "xil_types.h"
static inline void Xil_DCacheFlushRange(INTPTR addr, u32 len)
{
	(void)addr;
	(void)len;
}
static inline void Xil_DCacheInvalidateRange(INTPTR addr, u32 len)
{
	(void)addr;
	(void)len;
}
#endif
