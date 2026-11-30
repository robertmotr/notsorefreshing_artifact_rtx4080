#ifndef DEFINITIONS_H
#define DEFINITIONS_H

//#include <stdint.h>
#include <cuda_runtime.h>


//static dataType *pages_2MB;
#define gpuErrchk(ans) { gpuAssert((ans), __FILE__, __LINE__); }
inline void gpuAssert(cudaError_t code, const char *file, int line, bool abort=true)
{
        if (code != cudaSuccess)
        {
                fprintf(stderr,"GPUassert: %s %s %d\n", cudaGetErrorString(code), file, line);
                if (abort) exit(code);
        }
}

static inline uint64_t xorBits(long x) {
    int sum = 0;
    while(x != 0) {

        sum^=1;
        x ^= (x&-x);
    }
    return sum;
}

#define PAGE_SIZE (KB(4))
#define CacheBufferSizeMB 26
#define NumOfThreads 1024
#define AccessBytesSize ((128))
#define UVM_Chunk_Size (MB(2))
#define Threshold_Sample 16384
#define ExpectedNumberofBanks 1

#define MAX_XOR_BITS 26
#define POINTER_SIZE 33//(sizeof(uint64_t) * 8)
#define ADDRESS_ALIGNMENT 7
#define Percentage_ERR_HASH_Functions 100

#define GB(X) ((unsigned long)((X)*1024L*1024L*1024L))
#define MB(X) ((X)*1024L*1024L)
#define KB(X) ((X)*1024L)


#define GPU_L2_CACHE_LINE_SIZE 128
#define GPU_MAX_OUTER_LOOP_OPTIMIZED 1
#define THRESHOLD_MULTIPLIER 5
#define OUTLIER_DRAM_PERCENTAGE 10

#define MAX_BUF 1024
#define HEX_BASE 16
#define SUB_STRING "0x"
#define COMMAND_STR "echo %s | sudo -S dmesg -c\n"


typedef float timeType;

typedef uint32_t dataType;
typedef float dummyType;

#endif // DEFINITIONS_H
