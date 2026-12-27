#ifndef XIL_IO_H
#define XIL_IO_H
#include "xil_types.h"
#ifdef __cplusplus
extern "C" {
#endif
u32  Xil_In32(UINTPTR addr);
void Xil_Out32(UINTPTR addr, u32 val);
#ifdef __cplusplus
}
#endif
#endif
