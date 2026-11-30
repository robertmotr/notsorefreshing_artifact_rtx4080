#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <map>
#include <bits/stdc++.h> 
#include <stdio.h>
#include <sys/time.h>
#include<unistd.h>


#include "definitions.h"

#define PageSize (MB(2))
#define NumberofPages 1
#define TimeElements 500000
#define ThresholdFor1and0 800
#define Iterationsfor1 10 
#define Iterationsfor0 5000
#define NumberofTimingEvents 250
__device__ uint get_smid(void) {

     uint ret;

     asm("mov.u32 %0, %smid;" : "=r"(ret) );

     return ret;

}

__global__ void CompareTwoAddrs(volatile dataType* a,volatile dataType* b, dataType* time, dataType* dummy)
{
    //printf("In the comparison!\n");
    dataType temp;dataType temp1;
    dataType start, end;
    dataType sum=0;
    #pragma unroll 1
    for(int i=0;i<NumberofTimingEvents; i++ )
    {
        asm volatile("mov.u32 %0, %%clock;" : "=r"(start));//start = clock();
        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(a));
        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp1) : "l"(b));
        sum = sum + temp + temp1;
        asm volatile("mov.u32 %0, %%clock;" : "=r"(end));//end = clock();
        time[i] = (end - start);
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(a));
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(b));
    }
    *dummy = sum;
}

__global__ void Receiver( dataType* SpyAddress,
                          dataType* dummyVar,
                          dataType* times,
                          dataType* NumberofTotalSamples,
                          dataType* messageDuration)
{   

    dataType dummySum = 0;
    dataType nxtIdx = 0;
    uint64_t start,end;
    dataType duration;
    dataType numberofCons1s=0;
    dataType messageStarted=0;
    dataType messageFinished=0;
    dataType numberofMessageSamples=0;
    dataType previous=0;
    dataType HighToLow = 0;
    uint64_t StartClock;
    uint64_t EndClock;
    dataType syncPhase1=0;
    dataType syncPhase2=0;
    dataType SpyTemp0,SpyTemp1,SpyTemp2,SpyTemp3,SpyTemp4,SpyTemp5,SpyTemp6,SpyTemp7;
    dataType* Spyrow0 = &SpyAddress[0*32];
    dataType* Spyrow1 = &SpyAddress[2888*32];
    dataType* Spyrow2 = &SpyAddress[5376*32];
    dataType* Spyrow3 = &SpyAddress[7752*32];
    dataType* Spyrow4 = &SpyAddress[8528*32];
    dataType* Spyrow5 = &SpyAddress[10776*32];
    dataType* Spyrow6 = &SpyAddress[13392*32];
    dataType* Spyrow7 = &SpyAddress[16152*32];
    int loopVar = 0;
    int samplenumberforsyncphase1=0;
    int Gprev=0;

    printf("receiver SMID: %d\n",get_smid());

    #pragma unroll 1
    for(;loopVar<TimeElements;loopVar++)
    {     
        asm volatile("membar.gl;");
        asm volatile("mov.u64 %0, %clock64;" : "=l"(start));//start = clock();
        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(nxtIdx) : "l"(SpyAddress));//nxtIdx = (SpyAddress[nxtIdx]);
        
        dummySum += nxtIdx;
        asm volatile("mov.u64 %0, %clock64;" : "=l"(end));//end = clock();
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(SpyAddress));
        duration = end - start;
        times[loopVar] = duration;
        if((syncPhase1 == 1) && (syncPhase2==0))
        {
            asm volatile("discard.global.L2 [%0], 128;" : "+l"(SpyAddress));
            syncPhase2 = 1;
            #pragma unroll 1
            for(int loopVar2=0; loopVar2<Iterationsfor1*11;loopVar2++)
            {   
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp0) : "l"(Spyrow0));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp1) : "l"(Spyrow1));
                /*asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp2) : "l"(Spyrow2));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp3) : "l"(Spyrow3)); 
                /* asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp4) : "l"(Spyrow4));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp5) : "l"(Spyrow5));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp6) : "l"(Spyrow6));
                asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(SpyTemp7) : "l"(Spyrow7)); */ 
                
                dummySum = dummySum + SpyTemp0 + SpyTemp1 + SpyTemp2 + SpyTemp3;// + SpyTemp4 + SpyTemp5 + SpyTemp6 + SpyTemp7;
                
                asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow0));
                asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow1));
                /*asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow2));
                asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow3));
                /* asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow4));
                asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow5));
                asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow6));
                asm volatile ("discard.global.L2 [%0], 128;" : "+l"(Spyrow7)); */
            }
            clock_t spytimer = clock();
            clock_t endtimer = spytimer;
            while(endtimer - spytimer < Iterationsfor0)
            {
                endtimer = clock();
            }
            dummySum = dummySum +  endtimer - spytimer;
            continue;
        }

        if(previous < ThresholdFor1and0)
            numberofCons1s=0;

        if(duration > ThresholdFor1and0)
            numberofCons1s++;

        if(numberofCons1s >= 50)
        {
            if((previous > ThresholdFor1and0) && (duration < ThresholdFor1and0) && (syncPhase2 == 0) && (syncPhase1 == 0))
            {
                numberofCons1s = 0;
                syncPhase1 = 1;
                asm volatile("discard.global.L2 [%0], 128;" : "+l"(SpyAddress));
                //samplenumberforsyncphase1 = loopVar;
                //Gprev = previous;
                StartClock = clock();
                previous = duration;
                continue;
            }

            if((syncPhase1 == 1) && (syncPhase2==1) & (messageStarted==0))
            {
                numberofCons1s = 0;
                messageStarted=1;
                asm volatile("discard.global.L2 [%0], 128;" : "+l"(SpyAddress));
                previous = duration;
                continue;
            }

            if(messageStarted == 1)
            {
                numberofCons1s = 0;
                EndClock = clock();
                messageFinished=1;
            }
                
        }
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(SpyAddress));
        if(messageStarted == 1 && messageFinished == 0)
        {
            times[numberofMessageSamples] = duration;
            numberofMessageSamples++;
        } 
        //asm volatile("membar.gl;");
        previous = duration;
    }
    *NumberofTotalSamples = numberofMessageSamples-49;
    *dummyVar = dummySum;
    *messageDuration = EndClock-StartClock;
    printf("Receiver finished\n");
    /* printf("Start clock: %lld\n",StartClock);
    printf("End clock: %lld\n",EndClock);
    printf("SyncPhase1: %d\n",syncPhase1);
    printf("SyncPhase2: %d\n",syncPhase2);
    printf("messageStarted: %d\n",messageStarted);
    printf("messageFinished: %d\n",messageFinished);
    printf("samplenumberforsyncphase1: %d\n",samplenumberforsyncphase1);
    printf("Gprev: %d\n",Gprev); */
    
}


int main()
{
    //printf("Receiver Begin\n");
    std::vector <dataType*> addresses;
    dataType* receiverAddress;
    dataType* dummyAddress;
    dataType* dummyAddressHost;
    dataType* receiverDataDev;
    dataType* receiverDataHost;
    dataType* NumberofMessageSamples;
    dataType* MessageDuration;
    //clock_t start = clock();
    int c = 0;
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

    receiverAddress = addresses[addresses.size() - 1];// receiver took the address
    

    /* gpuErrchk(cudaMallocManaged((void**)&receiverAddress,PageSize));
    gpuErrchk(cudaMemPrefetchAsync(receiverAddress,PageSize,0,0));
    uint64_t  phy_addr = GetPhysicalAddress_KernelLog();
    printf("Receiver's address: 0x%llx\n",phy_addr); */


    /* dataType* timesHost;
    dataType* timesDev;
    gpuErrchk(cudaMalloc((void **) &timesDev,NumberofTimingEvents* sizeof(dataType)));
    timesHost = (dataType*) malloc(NumberofTimingEvents* sizeof(dataType));

    gpuErrchk(cudaMalloc((void **) &dummyAddress, sizeof(dataType)));
    dummyAddressHost = (dataType*) malloc( sizeof(dataType));
    dataType* basepointer = receiverAddress;
    for(int i=0; i<16384; i++)
    {
        dataType* secondaryPointer = receiverAddress + 32*i;
        CompareTwoAddrs<<<1,1>>>(basepointer ,secondaryPointer,timesDev,dummyAddress);
        gpuErrchk(cudaDeviceSynchronize());
        gpuErrchk(cudaMemcpy(timesHost,timesDev,NumberofTimingEvents*sizeof(dataType),cudaMemcpyDeviceToHost));
        gpuErrchk(cudaMemcpy(dummyAddressHost,dummyAddress,sizeof(dataType),cudaMemcpyDeviceToHost));
        dataType min = INT_MAX;
        dataType sum=0;
        for(int kk=0;kk<NumberofTimingEvents;kk++)
        {
            sum = sum + timesHost[kk];
            if(timesHost[kk] < min)
                min = timesHost[kk];
        }
        double average = (1.0* sum)/NumberofTimingEvents;
        printf("%d\n",min);
        //printf("%d\n",min);
    }
    return 0; */

    //clock_t end = clock();
    //printf("time for receiver to take the address: %d\n",end - start);
    //now receiver allocates buffer to record the data
    
    dummyAddress = receiverAddress + 32;
    NumberofMessageSamples = receiverAddress + 64;
    MessageDuration = receiverAddress + 128;
    dummyAddressHost = (dataType *) malloc(sizeof(dataType));
    gpuErrchk(cudaMalloc((void **)&receiverDataDev, TimeElements * sizeof(dataType)));
    receiverDataHost = (dataType *) malloc(TimeElements * sizeof(dataType));
    dataType* MessageDuration_Host = (dataType *) malloc(sizeof(dataType));
    dataType* NumberofMessageSamples_Host = (dataType *) malloc(sizeof(dataType));
    printf("Receiver has finished all allocations\n");
    usleep(1100000);
    
    //gpuErrchk(cudaMemPrefetchAsync(receiverDataDev,TimeElements * sizeof(dataType),0,0));
    //receiverDataDev = &receiver
    
    struct timeval tv;
    gettimeofday(&tv, NULL);
    printf("Receiver: Seconds: %ld, Microseconds: %ld\n", tv.tv_sec, tv.tv_usec);
    Receiver<<<1,1>>>(receiverAddress, dummyAddress, receiverDataDev,NumberofMessageSamples,MessageDuration);
    gpuErrchk(cudaDeviceSynchronize());
    gettimeofday(&tv, NULL);
    printf("Receiver: Seconds: %ld, Microseconds: %ld\n", tv.tv_sec, tv.tv_usec);
    
    gpuErrchk(cudaMemcpy(receiverDataHost,receiverDataDev,TimeElements * sizeof(dataType),cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(dummyAddressHost,dummyAddress,sizeof(dataType),cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(MessageDuration_Host,MessageDuration,sizeof(dataType),cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(NumberofMessageSamples_Host,NumberofMessageSamples,sizeof(dataType),cudaMemcpyDeviceToHost));

    FILE* fptr;
    char line[100];
    fptr = fopen("threshold.txt","w");
    double bandwidth = (1.0 * 2505000000)/((*MessageDuration_Host));
    bandwidth=bandwidth*10000;
    printf("Bandwidth: %.2f\n",bandwidth);
    //printf("Number of Samples: %d\n",*NumberofMessageSamples_Host);
    for(int i=0; i<(/* TimeElements */*NumberofMessageSamples_Host ); i++)
    {
        sprintf(line,"%d\n", receiverDataHost[i]);
        fputs(line, fptr);
    }
    fclose(fptr);
    return 0;
    
}