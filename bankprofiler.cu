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
#include<unistd.h>
//#include "helper.h"
#include "definitions.h"
#include <sys/time.h>
#include <string>


//#include "EvictionSetGenerator.cuh"
//#define N_Activations 100

#define MemAmount (10ULL * 1024 * 1024)
#define L2Buffer (32ULL * 1024 * 1024)

#define NumberofPages 1
#define PageSize (2UL*1024*1024)
#define NumberofAddresses 32
#define NumberofBanks 64
#define AddressesPerBlock 8
#define NumberofSamplesper 1


struct timeval tv_start;
struct timeval tv_end;

__device__ uint get_smid(void) {
     uint ret;
     asm("mov.u32 %0, %smid;" : "=r"(ret) );
     return ret;
}

__global__ void AccessandRecordTime(uint64_t * addresses,
                                    dataType* dummyVar,
                                    dataType* time,
                                    int N_Activations)
{
    uint64_t start,end;

    dataType temp1 = 0;
    dataType temp2 = 0;
    dataType temp3 = 0;
    dataType temp4 = 0;
    dataType temp5 = 0;
    dataType temp6 = 0;
    dataType temp7 = 0;
    dataType temp8 = 0;
    dataType sum = 0;

    int offset1;
    dataType* p1;
    dataType* p2;
    dataType* p3;
    dataType* p4;
    dataType* p5;
    dataType* p6;
    dataType* p7;
    dataType* p8;
    if(threadIdx.x == 0)
    {
        offset1 = blockIdx.x*AddressesPerBlock;
        p1 = (dataType*) addresses[offset1 + 0];
        p2 = (dataType*) addresses[offset1 + 1];
        p3 = (dataType*) addresses[offset1 + 2];
        p4 = (dataType*) addresses[offset1 + 3];
        p5 = (dataType*) addresses[offset1 + 4];
        p6 = (dataType*) addresses[offset1 + 5];
        p7 = (dataType*) addresses[offset1 + 6];
        p8 = (dataType*) addresses[offset1 + 7];    
    }
    //printf("addresses[blockIdx.x * 32 + threadIdx.x]: %lld\n",addresses[blockIdx.x * 32 + threadIdx.x]);
    //printf("SMID: %d\n",get_smid());
    //#pragma unroll 1
    //__syncthreads();
    //printf();
    #pragma unroll 1
    for(int k=0; k<N_Activations/NumberofSamplesper; k++)
    {   
        if(threadIdx.x == 0)
        {
            #pragma unroll 1
            for(int sampleNum=0; sampleNum<NumberofSamplesper; sampleNum++)
            {
                int offest = offset1 + (NumberofBanks)*k;//blockIdx.x*AddressesPerBlock + (NumberofBanks)*k
                int multiplier = (k*NumberofSamplesper) + sampleNum;
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp1) : "l"(p1));
                //sum = sum + temp1;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 0] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp2) : "l"(p2));
                //sum = sum + temp2;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 1] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp3) : "l"(p3));
                //sum = sum + temp3;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 2] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp4) : "l"(p4));
                //sum = sum + temp4;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 3] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp5) : "l"(p5));
                //sum = sum + temp5;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 4] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp6) : "l"(p6));
                //sum = sum + temp6;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 5] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp7) : "l"(p7));
                //sum = sum + temp7;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 6] = end - start;

                asm volatile ("membar.gl;");

                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(start));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp8) : "l"(p8));
                //sum = sum + temp8;
                asm volatile ("membar.gl;");
                asm volatile ("mov.u64 %0, %%clock64;" : "=l"(end));
                time[blockIdx.x*AddressesPerBlock + (NumberofBanks)*multiplier + 7] = end - start;

                sum = sum + temp1 + temp2 + temp3 + temp4 + temp5 + temp6 + temp7 + temp8;
                asm volatile ("membar.gl;");
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p1));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p2));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p3));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p4));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p5));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p6));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p7));
                asm volatile("discard.global.L2 [%0], 128;" : "+l"( p8));
            }
        }
        
        

        
        start = clock64();
        end = start;
        while(end - start < 75000)
        {
            end = clock64();
        }
        sum += end - start; 
    }
    //__syncthreads();
    *dummyVar = (dummyType) sum;
}



int main(int argc, char *argv[])
{
    gettimeofday(&tv_start, NULL);
    struct timeval tv;
    struct timeval tv2;
    gettimeofday(&tv, NULL);
    dataType* mainBuf;
    dataType* dummyVar_Dev;
    dataType* dummyVar_Host;
    dataType* timeHost;
    dataType* timeDev;
    uint64_t* addresses_block;
    uint64_t* addresses_Host;
    gpuErrchk(cudaDeviceReset());
    int length = NumberofAddresses;
    
    int N_Activations = std::stoi(argv[1]);
    int c = 0;
    std::vector <dataType*> addresses;
    while(1)
    {
        dataType* temp;
        cudaError_t err = (cudaMalloc((void **)&temp,PageSize));
        if(err != cudaSuccess)
        {
            //cudaFree(addresses[addresses.size()-1]);
            //addresses.pop_back();
            break;
        }
        addresses.push_back(temp);
        c++;
    }
    
    
    //Allocate the last NumberofPages pages 
    for(int i=0; i<(addresses.size() - 1);i++)
    {
        cudaFree(addresses[i]);
        //addresses.pop_back();
    }

    
    mainBuf = addresses[addresses.size()-1];
    dummyVar_Dev = mainBuf + 5000*32;
    addresses_block = (uint64_t*) (&mainBuf[5001*32]);

    dummyVar_Host = (dataType*) malloc(sizeof(dataType));

    gpuErrchk(cudaMalloc((void **)&timeDev,NumberofBanks * N_Activations * sizeof(dataType)));
    timeHost = (dataType*) malloc(NumberofBanks * N_Activations * sizeof(dataType));

    //printf("physical mem: 0x%llx\n",phy_addr);
    addresses_Host = (uint64_t*) malloc(NumberofBanks * sizeof(uint64_t));
    gpuErrchk(cudaMalloc((void **)&addresses_block,NumberofBanks * sizeof(uint64_t*)));


    
    std::set <int> addressCollections; 
    //addresses_Host[0] = (uint64_t) &mainBuf[0];
    int counter = 0;
    for(int i=0; i < 128;i = i + 8)
    {
        
        addresses_Host[counter] = (uint64_t) &mainBuf[  32*i  ];
        counter = counter+1;
        addresses_Host[counter] = (uint64_t) &mainBuf[32*(i+2)];
        counter = counter+1;
    }
    for(int i=256; i < (256+128);i = i + 8)
    {
        
        addresses_Host[counter] = (uint64_t) &mainBuf[  32*i  ];
        counter = counter+1;
        addresses_Host[counter] = (uint64_t) &mainBuf[32*(i+2)];
        counter = counter+1;
    }
    gpuErrchk(cudaMemcpy(addresses_block,addresses_Host,NumberofBanks * sizeof(uint64_t),cudaMemcpyHostToDevice));
    
    cudaDeviceSynchronize();
    
    //usleep(500000);
    //printf("\n\nStarted\n\n");
    //sleep(1);
    
    //printf("Receiver: Seconds: %ld, Microseconds: %ld\n", abs(tv2.tv_sec - tv.tv_sec),abs(tv2.tv_usec- tv.tv_usec));
    //printf("\n\nStarted\n\n");
    gettimeofday(&tv2, NULL);
    int timeLeft = 4000000 - (abs(tv2.tv_sec - tv.tv_sec)*1000000 + (abs(tv2.tv_usec- tv.tv_usec)));
    //printf("t: %d\n",timeLeft);
    usleep(timeLeft);
    gettimeofday(&tv_end, NULL);
    //printf("Settle-in Seconds: %ld, Microseconds: %ld\n", abs(tv_end.tv_sec - tv_start.tv_sec),abs(tv_end.tv_usec- tv_start.tv_usec));
    gettimeofday(&tv, NULL);
    AccessandRecordTime<<<8,1>>>(addresses_block, dummyVar_Dev,timeDev,N_Activations);
    cudaDeviceSynchronize();
    gettimeofday(&tv2, NULL);
    //printf("Kernel Seconds: %ld, Microseconds: %ld\n", abs(tv2.tv_sec - tv.tv_sec),abs(tv2.tv_usec- tv.tv_usec));
    //printf("Profiling ended...\n");
    gpuErrchk(cudaMemcpy(dummyVar_Host,dummyVar_Dev,sizeof(dummyType), cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(timeHost,timeDev,NumberofBanks * N_Activations * sizeof(int), cudaMemcpyDeviceToHost));
    
    

    for(int i=0; i<N_Activations; i++)
    {
        for(int k=i*NumberofBanks;k<(i*NumberofBanks+NumberofBanks);k++)
        {
            if(k != i*NumberofBanks+NumberofBanks-1)
                printf("%d, ",timeHost[k]);
            else
                printf("%d",timeHost[k]);
            
        }
        printf("\n");
    }   

    return 0;
}