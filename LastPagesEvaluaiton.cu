#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <bits/stdc++.h> 

#include "definitions.h"
using namespace std;
#define NumberofTimingEvents 250

#define EvictionBufferSize MB(20)
#define EvictionNumbers numHashedAddr
#define TimeElements 1000
#define MessageLength 2
#define NUM_STREAMS 2
static dataType* pages_2MB;
static dataType* timesDev;
static dataType* timesHost;
static dataType* dummyHost;
static dataType* dummyDev;

__device__ uint get_smid(void) 
{
     uint ret;
     asm("mov.u32 %0, %smid;" : "=r"(ret) );
     return ret;
}

__global__ void Communication(
                              volatile dataType* SpyAddress,
                              volatile dataType* TrojanAddress,
                              dataType* dummyVar,
                              dataType* times,
                              char* message,
                              dataType mesLen,
                              int R_or_S)
{
    if(R_or_S == 0)
    {   
        dataType start,end;
        dataType nxtIdx=0;

        dataType dummySumReceiver=0;
        if(blockIdx.x == 1){
            for(int loopVar=0; loopVar<TimeElements;loopVar++)
            {
                clock_t tr = clock();
                while(clock() - tr < 500){}
                dummySumReceiver += tr;
                __threadfence();
                if(threadIdx.x == 0)
                {
                    asm volatile("mov.u32 %0, %%clock;" : "=r"(start));//start = clock();
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(nxtIdx) : "l"(SpyAddress)); //nxtIdx = SpyAddress[nxtIdx];
                    dummySumReceiver += nxtIdx;
                    asm volatile("mov.u32 %0, %%clock;" : "=r"(end));//end = clock();
                    
                    times[loopVar] = (end - start);
                   
                    asm volatile("discard.global.L2 [%0], 128;" : "+l"(SpyAddress));
                }
            }
            *dummyVar += dummySumReceiver;
        }
    }
    else
    {
        dataType dummySumSender = 0;
        dataType start,end;
        
        int i=0; 
        if(threadIdx.x == 0)
        {
            dataType index1;
            int counter = 0;
            while(i<mesLen)
            {
                if(message[i] == '1')
                {
                    for(int k=0; k <100000; k++)
                    {    
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(index1) : "l"(TrojanAddress)); 
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress));
                    }
                }
                else
                {
                    clock_t start1 = clock();
                    while(clock() - start1 < 30000){}
                }
                i++;
            }
        
        *dummyVar += dummySumSender;
        }
    }
}


__global__ void CompareTwoAddrs(volatile dataType* a,volatile dataType* b, dataType* time, dataType* dummy)
{
    dataType temp;dataType temp1;
    dataType start, end;
    dataType sum=0;
    #pragma unroll 1
    for(int i=0;i<NumberofTimingEvents + 1; i++ )
    {
        asm volatile("mov.u32 %0, %%clock;" : "=r"(start));
        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(a));
        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp1) : "l"(b));
        sum = sum + temp1 + temp;
        asm volatile("mov.u32 %0, %%clock;" : "=r"(end));//end = clock();
        if(i>0)
            time[i-1] = (end - start);
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(a));
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(b));
    }
    *dummy = sum;
}


double MeasureAccessTime(dataType* a, dataType* b, dataType* timesDev, dataType* timesHost, dataType* dummyHost, dataType* dummyDev )
{

    CompareTwoAddrs<<<1,1>>>(a, b, timesDev, dummyDev);

    gpuErrchk(cudaDeviceSynchronize());
    gpuErrchk(cudaMemcpy(timesHost,timesDev,NumberofTimingEvents*sizeof(dataType),cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(dummyHost,dummyDev,sizeof(dataType),cudaMemcpyDeviceToHost));
    dataType min = INT_MAX;
    dataType sum = 0;
    for(int kk=0;kk<NumberofTimingEvents;kk++)
    {
        sum = sum + timesHost[kk];
        if(timesHost[kk] < min)
            min = timesHost[kk];
    }
    return 1.0*min;//(1.0*sum/NumberofTimingEvents);

}

int main(int argc, char *argv[])
{
    vector<dataType*> addresses;
    dataType* dummy;
    dataType* dummy_host;
    dataType* times;
    dataType* times_host;
    
    char* messageHost;
    char* messageDev;
    dataType* receiver;
    dataType* sender;
    dataType* receiver_page;
    FILE* fptr;
    char line[100];
    double sum=0.0;
    int c=0;
    while(1)
    {
        dataType* temp;
        cudaError_t err = (cudaMalloc((void **)&temp,UVM_Chunk_Size));
        
        if(err != cudaSuccess)
        {
            break;
        }
        addresses.push_back(temp);
        c++;
    }
    for(int i=0; i<(addresses.size()-2);i++)
    {
        cudaFree(addresses[i]);
    }
    receiver_page = addresses[addresses.size()-1];
    receiver = receiver_page;
    sender = receiver_page; // [4080] was addresses[addresses.size()-2]. Same page for both addresses, so the block numbers printed here can be given to RFM_leakage.

    cudaStream_t streams[NUM_STREAMS];

    gpuErrchk(cudaMalloc((void **) &timesDev,NumberofTimingEvents*sizeof(dataType)));
    timesHost = (dataType*) malloc(NumberofTimingEvents * sizeof(dataType));

    gpuErrchk(cudaMalloc((void **) &dummyDev,sizeof(dataType)));
    dummyHost = (dataType*) malloc(sizeof(dataType));

    gpuErrchk(cudaMalloc((void **) &dummy,sizeof(dataType)));
    dummy_host = (dataType*) malloc(sizeof(dataType));
    times_host = (dataType*) malloc(TimeElements*sizeof(dataType));
    messageHost = (char*) malloc(MessageLength*sizeof(char));
    
    gpuErrchk(cudaMalloc((void **) &times,TimeElements*sizeof(dataType)));
    gpuErrchk(cudaMalloc((void **) &messageDev,MessageLength*sizeof(char)));   

    for(int i=0; i<MessageLength; i++)
    {
        if(i%2==0)
            messageHost[i] = '1'; 
        else
            messageHost[i] = '0';
    }

    gpuErrchk(cudaMemcpy(messageDev,messageHost,MessageLength*sizeof(char),cudaMemcpyHostToDevice));

    double conflictThreshold = 680; // default to 680 if not specified otherwise
    int referenceBlock       = 0;   // default to 0 if not specified otherwise

    if (argc > 1) 
    {
        conflictThreshold = atof(argv[1]);
    }
    if (argc > 2)
    {
        referenceBlock = atoi(argv[2]);
    }
    FILE* conflictFile = fopen("conflict_times.txt","w");        // [4080] every pair time, for the Figure 4 histogram
    vector <int> Rowcollisions;
    for(int i=0; i<16384;i++)
    {
        double time = MeasureAccessTime(receiver + referenceBlock*32,sender+i*32,timesDev,timesHost,dummyHost,dummyDev);
        fprintf(conflictFile,"%d %f\n",i,time); // [4080]
        if(time > conflictThreshold) // [4080] was 750.0
        {
            //printf("%d\n",i);
            Rowcollisions.push_back(i);
        }
            
    }
    fclose(conflictFile); // [4080]
    FILE* rfmFile = fopen("rfm_times.txt","w"); // [4080] mean probe time per same-bank block
   
    for(int i=0; i<Rowcollisions.size(); i++)
    {
        for(int ix=0; ix<NUM_STREAMS; ix++)
        {
            cudaStreamCreate(&streams[ix]); 
            Communication<<<2-ix,1,0,streams[ix]>>>(receiver + referenceBlock*32 ,
                                                     sender + Rowcollisions[i]*32,
                                                     dummy,
                                                     times,
                                                     messageDev,
                                                     MessageLength,
                                                     ix);
        }
        
        cudaDeviceSynchronize();
        gpuErrchk(cudaMemcpy(times_host,times,TimeElements*sizeof(dataType),cudaMemcpyDeviceToHost));
        gpuErrchk(cudaMemcpy(dummy_host,dummy,sizeof(dataType), cudaMemcpyDeviceToHost));
        sum = 0.0;
        for(int k=150; k<500;k++)
        {
            sum += times_host[k];
        }
        
        sum = sum/350.0;
        fprintf(rfmFile,"%d %f\n",Rowcollisions[i],sum); // [4080]
        if(sum>3000.0)
            printf("%d\n",Rowcollisions[i]);
    }
    
    fclose(rfmFile); // [4080]
    cudaDeviceReset();
    return 0;
}
