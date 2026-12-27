#ifndef SLEEP_H
#define SLEEP_H
#ifdef _WIN32
#include <windows.h>
static inline unsigned sleep(unsigned s) { Sleep(s * 1000U); return 0; }
static inline int usleep(unsigned us) { Sleep((us + 999U) / 1000U); return 0; }
#else
#include <unistd.h>
#endif
#endif
