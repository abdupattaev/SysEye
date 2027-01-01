#pragma once
#include <stdint.h>

typedef struct {
    uint32_t busy, idle;
} LSTicks;

typedef struct {
    uint64_t total, used, wired, compressed, swap, swapTotal;
    uint64_t received, sent;
    int hasNetwork, hasSwap;
} LSHost;

typedef struct {
    int pid, threads;
    char name[128];
    uint64_t birth, timeNS, memory, readBytes, writtenBytes;
    int hasUsage;
} LSProc;

int lsCores(LSTicks *out, int capacity);
LSHost lsHost(void);
int lsProcesses(LSProc *out, int capacity);
uint64_t lsAppCPU(int pid);
