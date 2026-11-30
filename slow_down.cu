#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <map>
#include <bits/stdc++.h> 
#include <stdio.h>
#include <stdlib.h>
#include <pthread.h>
#include <sys/time.h>

//#include "helper.h"
//#include "definitions.h"
//#include "EvictionSetGenerator.cuh"
//#define N_Activations 100

#define PAGE_SIZE (MB(2))

#define GB(X) ((unsigned long)((X)*1024L*1024L*1024L))
#define MB(X) ((X)*1024L*1024L)
#define KB(X) ((X)*1024L)

#define warpSz 32 //*modified*
#define GPU_L2_CACHE_LINE_SIZE 128


using namespace std;

#define gpuErrchk(ans) { gpuAssert((ans), __FILE__, __LINE__); }
inline void gpuAssert(cudaError_t code, const char *file, int line, bool abort=true)
{
        if (code != cudaSuccess)
        {
                fprintf(stderr,"GPUassert: %s %s %d\n", cudaGetErrorString(code), file, line);
                if (abort) exit(code);
        }
}

#define NumberofSubBanks 192
#define NumberofRowsPerSbBank 3
#define AddressesPerBlock 8
#define SlowDownConstant 1000000
#define PhysicalAddress 0x1e5000000
#define NUM_STREAMS 2


struct timeval tv_start;
struct timeval tv_end;


#define MAX_LINE_LENGTH 1000
#define MAX_NUMBERS_PER_LINE 300

void process_line(char *line,vector<vector<int>> &rfm_gr) {
    int numbers[MAX_NUMBERS_PER_LINE];
    int count = 0;
    vector<int> temp;
    char *token = strtok(line, ", ");
    while (token != NULL && count < MAX_NUMBERS_PER_LINE) {
        numbers[count++] = atoi(token);
        token = strtok(NULL, ", ");
    }
    int group_start = 0;

    for (int i = 1; i < count; i++) {
        if (numbers[i] - numbers[group_start] > 168) {
            temp.push_back(numbers[group_start]);
            group_start = i;  // Start a new group
        }
    }
    temp.push_back(numbers[group_start]);
    rfm_gr.push_back(temp);
}

__device__ uint get_smid(void) {
     uint ret;
     asm("mov.u32 %0, %smid;" : "=r"(ret) );
     return ret;
}




__global__ void SlowDown(uint64_t * addresses,
                        uint32_t* dummyVar,
                        int i)
{

    uint64_t start,end;

    uint32_t temp1=0;
    uint32_t temp2=0;
    uint32_t temp3=0;
    uint32_t sum = 0;
    uint32_t* p1;
    uint32_t* p2;
    uint32_t* p3;
    if(blockIdx.x == 0)
    {

        p1 = (uint32_t*) addresses[threadIdx.x*NumberofRowsPerSbBank + 0];
        p2 = (uint32_t*) addresses[threadIdx.x*NumberofRowsPerSbBank + 1];
        p3 = (uint32_t*) addresses[threadIdx.x*NumberofRowsPerSbBank + 2];
        while((temp1 == 0))
        {   
            for(int slowFactor=0; slowFactor<SlowDownConstant; slowFactor++)
            {
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp1) : "l"(p1));

                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p1));

            } 

        }

    
    }
    else
    {
        if(threadIdx.x<64)
        {        
            p1 = (uint32_t*) addresses[threadIdx.x*NumberofRowsPerSbBank + 0 + 128*NumberofRowsPerSbBank];

            while((temp1 == 0))
            {   
                for(int slowFactor=0; slowFactor<SlowDownConstant; slowFactor++)
                {
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp1) : "l"(p1));

                    asm volatile("discard.global.L2 [%0], 128;" : "+l"( p1));

                } 
            }

        }
        
    }
}



int main(int argc, char *argv[])
{
    gettimeofday(&tv_start, NULL);
    struct timeval tv;
    struct timeval tv2;
    uint32_t* mainBuf;

    uint32_t* dummyVar_Dev;
    uint32_t* dummyVar_Host;

    uint32_t* timeHost;
    uint32_t* timeDev;

    uint64_t* addresses_block;
    uint64_t* addresses_Host;

    //FILE *file;
    char *filename = "rfm_groups_dummy_woutCH.txt"; // Change this to your file's path
    char line[MAX_LINE_LENGTH]; // Buffer to store each line

    vector<vector<int>> RFM_Groups_rows;

    gpuErrchk(cudaDeviceReset());
    
    vector <uint32_t*> addresses;
    while(1)
    {
        uint32_t* temp;
        cudaError_t err = (cudaMalloc((void **)&temp,PAGE_SIZE));
        
        if(err != cudaSuccess)
        {
            break;
        }
        addresses.push_back(temp);
    }
    for(int i=0; i<(addresses.size()-1);i++)
    {
        cudaFree(addresses[i]);
    }
    
    mainBuf = addresses[addresses.size() - 1];
    
    dummyVar_Dev = mainBuf + 5000*32;
    //addresses_block = (uint64_t*) (&mainBuf[5001*32]);

    dummyVar_Host = (uint32_t*) malloc(sizeof(uint32_t));

    addresses_Host = (uint64_t*) malloc(NumberofSubBanks * NumberofRowsPerSbBank * sizeof(uint64_t));
    gpuErrchk(cudaMalloc((void **)&addresses_block,NumberofSubBanks * NumberofRowsPerSbBank * sizeof(uint64_t*)));


    FILE *file = fopen("rfm_groups_dummy_woutCH.txt", "r");
    if (file == NULL) {
        printf("Error: Could not open file.\n");
        return 1;
    }

    while (fgets(line, sizeof(line), file)) {
        line[strcspn(line, "\n")] = '\0';
        process_line(line,RFM_Groups_rows);
    }

    fclose(file);

    file = fopen("rfm_perRow_oneCacheBlock.txt", "w");
    int counter = 0;
    for(int i=0; i<RFM_Groups_rows.size();i++)
    {
        for(int k=0; k< RFM_Groups_rows[i].size(); k++)
        {
            sprintf(line,"%d, ",RFM_Groups_rows[i][k]);
            fputs(line, file);
            if(k<NumberofRowsPerSbBank)
            {
                addresses_Host[counter] = (uint64_t) &mainBuf[32*RFM_Groups_rows[i][k]];
                counter++;
            }
        }
        sprintf(line,"\n");
        fputs(line, file);
    }
    fclose(file);

    

    
    gpuErrchk(cudaMemcpy(addresses_block,addresses_Host,NumberofSubBanks * NumberofRowsPerSbBank * sizeof(uint64_t),cudaMemcpyHostToDevice));
    
    cudaDeviceSynchronize();
    
    
    cudaStream_t streams[NUM_STREAMS];
    gettimeofday(&tv_end, NULL);
    printf("Settle-in Seconds: %ld, Microseconds: %ld\n", abs(tv_end.tv_sec - tv_start.tv_sec),abs(tv_end.tv_usec- tv_start.tv_usec));
    gettimeofday(&tv, NULL);
    SlowDown<<<2,128>>>(addresses_block,dummyVar_Dev,0);
    gpuErrchk(cudaDeviceSynchronize());
    
    
    
    gettimeofday(&tv2, NULL);
    gpuErrchk(cudaMemcpy(dummyVar_Host,dummyVar_Dev,sizeof(uint32_t),cudaMemcpyDeviceToHost)); 
    
    
    return 0;
}