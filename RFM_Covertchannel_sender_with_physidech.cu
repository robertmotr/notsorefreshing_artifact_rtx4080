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
#define ReceiverPhysicalAddress 0xa800000
#define SenderPhysicalAddress 0x1e5000000
#define Iterationsfor1 10
#define Iterationsfor0 3200
#define LengthOfMessage 10000
#define CacheLineSize 128
#define NumberofSameBankAddresses 8
#define ThresholdFor1and0 775
#define ReceiverSentData 3000


__device__ uint get_smid(void) {

     uint ret;

     asm("mov.u32 %0, %smid;" : "=r"(ret) );

     return ret;

}


bool CheckMASKCorrectness(uint64_t baseaddr, uint64_t secondary)
{
uint64_t masks[] = {
                    0x4c100800,
                    0x2409a400,
                    0x9f0800,
                    0x2322a000,
                    0x28ea0000,
                    0x51812800,
                    0x645500,
                    };

    int num = (sizeof(masks))/sizeof(uint64_t);
    //printf("Number of masks checked: %lld\n",num);
    uint64_t maskRes[num];
    for(int i=0; i<num;i++)
    {
        maskRes[i] = xorBits(baseaddr & masks[i]);
        //printf("masks: %d ",maskRes[i]);
    }           
    int counter = 0;
    int correct = 0;
    int tempC;
    tempC=0;
    for(int k=0; k<num;k++)
    {
        uint64_t r= xorBits(secondary & masks[k]);
        //printf("r: ox%llx\n",r);
        if( (xorBits(secondary & masks[k]) == maskRes[k]) )
            tempC++;
        //printf("tempC: %d\n",tempC);
    } 

    if(tempC >= num)
    {
        return true;
    }
    return false;
}

__global__ void Sender(uint64_t* SenderAddress,
                       dataType* dummyVar,
                       char* message,
                       dataType  messageLength,
                       dataType* ContentionFromReceiver)
{
    if(get_smid() != 0)
    {
        
        dataType dummySum = 0;
        dataType nxtIdx = 0;
        //printf("sender SMID: %d\n",get_smid());
        //printf("sender timeStamp: %lld\n",clock());
        dataType* TrojanAddress0 = (dataType*) SenderAddress[0];
        dataType* TrojanAddress1 = (dataType*) SenderAddress[1];
        dataType* TrojanAddress2 = (dataType*) SenderAddress[2];
        dataType* TrojanAddress3 = (dataType*) SenderAddress[3];
        dataType* TrojanAddress4 = (dataType*) SenderAddress[4];
        dataType* TrojanAddress5 = (dataType*) SenderAddress[5];
        dataType* TrojanAddress6 = (dataType*) SenderAddress[6];
        dataType* TrojanAddress7 = (dataType*) SenderAddress[7];
        
        dataType TrojanTemp0 = 0;
        dataType TrojanTemp1 = 0;
        dataType TrojanTemp2 = 0;
        dataType TrojanTemp3 = 0;
        dataType TrojanTemp4 = 0;
        dataType TrojanTemp5 = 0;
        dataType TrojanTemp6 = 0;
        dataType TrojanTemp7 = 0;
        //printf("sender started!\n");
        uint64_t start,end;
        clock_t spytimer = clock();
        clock_t endtimer = spytimer;
        while(endtimer - spytimer < 42499)
        {
            endtimer = clock();
        }
        dummySum = dummySum +  (endtimer - spytimer);
        dataType syncBegin = 0;
        dataType syncBeginPhase1 = 0;
        dataType syncEnd = 0;
        dataType duration;
        dataType numberofCons1s=0;
        dataType previous=0;
        dataType sendStartPattern=0;
        dataType highs=0;
        int trial=0;
        printf("sender SMID: %d\n",get_smid());
        
        for(int mesBit = 0; mesBit<messageLength+1; mesBit++)
        {
            //printf("mesBit: %d\n",mesBit);
            if(syncBeginPhase1 == 0 && syncBegin == 0)//start message to receiver
            {
                syncBeginPhase1 = 1;
                #pragma unroll 1
                for(int loopVar=0; loopVar<Iterationsfor1*11;loopVar++)
                {   
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp0) : "l"(TrojanAddress0));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp1) : "l"(TrojanAddress1));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp2) : "l"(TrojanAddress2));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp3) : "l"(TrojanAddress3)); 
                   
                    dummySum = dummySum + TrojanTemp0 + TrojanTemp1 + TrojanTemp2 + TrojanTemp3;
                    
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress0));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress1));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress2));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress3));
                }
                clock_t spytimer = clock();
                clock_t endtimer = spytimer;
                while(endtimer - spytimer < Iterationsfor0)
                {
                    endtimer = clock();
                }
                dummySum = dummySum +  endtimer - spytimer;
                mesBit = mesBit-1;

                continue;
            }

            if((syncBeginPhase1==1) && (syncBegin==0))// Listen to receiver
            {
                
                while(trial<ReceiverSentData)
                {
                    
                    asm volatile("membar.gl;");
                    asm volatile("mov.u64 %0, %clock64;" : "=l"(start));//start = clock();
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(nxtIdx) : "l"(TrojanAddress4));//nxtIdx = (SpyAddress[nxtIdx]);
                    
                    dummySum += nxtIdx;
                    asm volatile("mov.u64 %0, %clock64;" : "=l"(end));//end = clock();
                    asm volatile("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress4));
                    duration = end - start;
                    ContentionFromReceiver[trial] = duration;

                    if(previous < ThresholdFor1and0)
                        numberofCons1s=0;

                    if(duration > ThresholdFor1and0)
                    {
                        numberofCons1s++;
                        //highs++;
                    }

                    if(numberofCons1s >= 50)
                    {
                        if((previous > ThresholdFor1and0) && (duration < ThresholdFor1and0))
                        {
                            numberofCons1s = 0;
                            syncBegin = 1;
                            mesBit = mesBit-1;
                            //printf("Hellooooo\n");
                            trial = trial+ReceiverSentData;
                        }
                    }
                    trial++;
                    
                    previous = duration;
                }
                continue;
                /* if(trial == 1000)
                {
                    if(syncBegin==0)
                    {
                        mesBit = mesBit-1;
                        syncBeginPhase1=0;
                        continue;
                    }
                } */
                
            } 

            if((sendStartPattern==0) && (mesBit == 0) && (syncBegin == 1))//start message to receiver
            {
                sendStartPattern=1;
                #pragma unroll 1
                for(int loopVar=0; loopVar<Iterationsfor1*11;loopVar++)
                {   
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp0) : "l"(TrojanAddress0));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp1) : "l"(TrojanAddress1));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp2) : "l"(TrojanAddress2));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp3) : "l"(TrojanAddress3)); 
                   
                    dummySum = dummySum + TrojanTemp0 + TrojanTemp1 + TrojanTemp2 + TrojanTemp3;
                    
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress0));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress1));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress2));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress3));
                }
                clock_t spytimer = clock();
                clock_t endtimer = spytimer;
                while(endtimer - spytimer < Iterationsfor0)
                {
                    endtimer = clock();
                }
                dummySum = dummySum +  endtimer - spytimer;
                mesBit = mesBit-1;

                continue;
            }

            if(syncEnd == 0 && mesBit == messageLength)//synchronization
            {
                syncEnd = 1;
                #pragma unroll 1
                for(int loopVar=0; loopVar<Iterationsfor1*11;loopVar++)
                {   
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp0) : "l"(TrojanAddress0));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp1) : "l"(TrojanAddress1));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp2) : "l"(TrojanAddress2));
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp3) : "l"(TrojanAddress3)); 
                   
                    dummySum = dummySum + TrojanTemp0 + TrojanTemp1 + TrojanTemp2 + TrojanTemp3;
                    
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress0));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress1));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress2));
                    asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress3));
                }
                clock_t spytimer = clock();
                clock_t endtimer = spytimer;
                while(endtimer - spytimer < Iterationsfor0*2)
                {
                    endtimer = clock();
                }
                dummySum = dummySum +  endtimer - spytimer;
                mesBit = mesBit-1;

                continue;
            }
 
            if((sendStartPattern==1))
            {
                if(message[mesBit] == '1')
                {
                    //printf("Bit 1\n");
                    //#pragma unroll 1
                    for(int loopVar=0; loopVar<Iterationsfor1;loopVar++)
                    {   
                        //asm volatile("mov.u32 %0, %%clock;" : "=r"(start));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp0) : "l"(TrojanAddress0));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp1) : "l"(TrojanAddress1));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp2) : "l"(TrojanAddress2));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp3) : "l"(TrojanAddress3)); 
                        /* asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp4) : "l"(TrojanAddress4));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp5) : "l"(TrojanAddress5));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp6) : "l"(TrojanAddress6));
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(TrojanTemp7) : "l"(TrojanAddress7)); */
                        //asm volatile ("membar.gl;");
                        
                        //dummySum = dummySum + TrojanTemp0 + TrojanTemp1 + TrojanTemp2 + TrojanTemp3 + TrojanTemp4 + TrojanTemp5 + TrojanTemp6 + TrojanTemp7;
                        //asm volatile("mov.u32 %0, %%clock;" : "=r"(end));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress0));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress1));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress2));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress3));
                        /* asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress4));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress5));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress6));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress7));  */
                        //nxtIdx++;
                        //printf("end-start: %d\n",end-start);
                    }
                }
                else
                {
                    //printf("Bit 0\n");
                    clock_t spytimer = clock();
                    clock_t endtimer = spytimer;
                    while(endtimer - spytimer < Iterationsfor0)
                    {
                        endtimer = clock();
                    }
                    dummySum = dummySum +  endtimer - spytimer;
                }
            }
            
        }
        
        /*clock_t spytimer = clock();
        clock_t endtimer = spytimer;
        while(endtimer - spytimer < 4249999999)
        {
            endtimer = clock();
        }
        dummySum = dummySum +  (endtimer - spytimer);*/
        //printf("nxtIdx: %d\n",nxtIdx);
        *dummyVar = dummySum + syncBeginPhase1;
        //printf("sender timeStamp: %lld\n",clock());
        printf("sender finished!\n");
        printf("syncBeginPhase1: %d\n",syncBeginPhase1);
        /* printf("syncBegin: %d\n",syncBegin);
        printf("number of consequetive 1s: %d\n",numberofCons1s);
        printf("highs: %d\n",highs);
        printf("trials: %d\n",trial);   */
    }
    
    
}

int main()
{
    //printf("Sender Begin\n");
    std::vector <dataType*> addresses;
    dataType* senderAddress;
    uint64_t* SenderAddressesCollected_Host;
    uint64_t* SenderAddressesCollected_Device;
    char* messageDev;
    char* messageHost;
    dataType* dummyHost;
    dataType* dummyDev;

    dataType* contentionFromReceiver_dev;
    dataType* contentionFromReceiver_host;
    
    
    SenderAddressesCollected_Host = (uint64_t *) malloc(NumberofSameBankAddresses*sizeof(uint64_t));
    messageHost = (char *) malloc(LengthOfMessage*sizeof(char));
    dummyHost = (dataType *) malloc(sizeof(dataType));
    int c=0;
    //usleep(200000);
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
    for(int i=0; i<(addresses.size() - NumberofPages);i++)
    {
        cudaFree(addresses[i]);
    }

    senderAddress = addresses[addresses.size() - 1]; // sender took the address*/
    /* gpuErrchk(cudaMallocManaged((void**)&senderAddress,PageSize));
    gpuErrchk(cudaMemPrefetchAsync(senderAddress,PageSize,0,0));
    uint64_t  phy_addr = GetPhysicalAddress_KernelLog();
    printf("Sender's address: 0x%llx\n",phy_addr); */
    //gpuErrchk(cudaMalloc((void **) &SenderAddressesCollected_Device, NumberofSameBankAddresses*sizeof(uint64_t)));
    SenderAddressesCollected_Device =(uint64_t*) &senderAddress[5000*32];
    gpuErrchk(cudaMalloc((void**)&messageDev,LengthOfMessage*sizeof(char)));
    //gpuErrchk(cudaMemPrefetchAsync(messageDev,LengthOfMessage*sizeof(char),0,0));
    dummyDev = &senderAddress[7000*32];
    
    gpuErrchk(cudaMalloc((void**)&contentionFromReceiver_dev,ReceiverSentData*sizeof(dataType)));
    contentionFromReceiver_host = (dataType*) malloc(ReceiverSentData*sizeof(dataType));
    int counter = 0;
    SenderAddressesCollected_Host[0] = (uint64_t) &senderAddress[1416*32];
    SenderAddressesCollected_Host[1] = (uint64_t) &senderAddress[3776*32];
    SenderAddressesCollected_Host[2] = (uint64_t) &senderAddress[4106*32];
    SenderAddressesCollected_Host[3] = (uint64_t) &senderAddress[7104*32];
    SenderAddressesCollected_Host[4] = (uint64_t) &senderAddress[1417*32];
    SenderAddressesCollected_Host[5] = (uint64_t) &senderAddress[3777*32];
    SenderAddressesCollected_Host[6] = (uint64_t) &senderAddress[4107*32];
    SenderAddressesCollected_Host[7] = (uint64_t) &senderAddress[7105*32];
    //uint64_t senderAddressPhysical = phy_addr;//s0x1e4e00000;//0x8e00000 + (c) * (UVM_Chunk_Size);
    /* for(int i=0; i<((PageSize)/(CacheLineSize)); i++)
    {
        if(CheckMASKCorrectness(ReceiverPhysicalAddress, senderAddressPhysical + i*CacheLineSize))
        {
            if(counter < NumberofSameBankAddresses)
            {
                SenderAddressesCollected_Host[counter] = (uint64_t) &senderAddress[i*32];
                //printf("i: %d\n",i);
                i = i + 256;
                counter++;
            }
            else
            {
                break;
            }
        }
    } */
    int NC1 = 0;
    int prevBit=0;
    int nof1=0;
    int nof0=0;
    srand(time(NULL));
    for(int i=0; i<LengthOfMessage;i++)
    {
        int randombit = rand()%2;
        if(prevBit == 0)
            NC1=0;
        if(randombit == 1)
            NC1++;
        if(NC1 >= 8)
            randombit = 0;
        messageHost[i] = 48 + randombit;
        if(randombit==1)
            nof1++;
        else
            nof0++;

        prevBit=randombit;   
        /* if(i%2 == 0)
            messageHost[i] = '1';
        else
            messageHost[i] = '0';   */
    }
    //printf("#1s: %d and #0s: %d\n",nof1,nof0);

    gpuErrchk(cudaMemcpy(SenderAddressesCollected_Device,SenderAddressesCollected_Host,NumberofSameBankAddresses*sizeof(uint64_t),cudaMemcpyHostToDevice));
    gpuErrchk(cudaMemcpy(messageDev,messageHost,LengthOfMessage*sizeof(char),cudaMemcpyHostToDevice));
    usleep(60000);
    struct timeval tv;
    gettimeofday(&tv, NULL);
    printf("Sender: Seconds: %ld, Microseconds: %ld\n", tv.tv_sec, tv.tv_usec);
    Sender<<<2,1>>>(SenderAddressesCollected_Device,dummyDev,messageDev,LengthOfMessage,contentionFromReceiver_dev);
    gpuErrchk(cudaDeviceSynchronize());
    gettimeofday(&tv, NULL);
    printf("Sender: Seconds: %ld, Microseconds: %ld\n", tv.tv_sec, tv.tv_usec);
    
    
    gpuErrchk(cudaMemcpy(dummyHost,dummyDev,sizeof(dataType),cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(contentionFromReceiver_host,contentionFromReceiver_dev,ReceiverSentData*sizeof(dataType),cudaMemcpyDeviceToHost));

    // some delay before sending the data
    // wait for receiver to be placed
    FILE* fptr;
    char line[100];
    fptr = fopen("randomcovertmes.txt","w");
    
    for(int i=0; i<(LengthOfMessage); i++)
    {
        sprintf(line,"%c", messageHost[i]);
        fputs(line, fptr);
    }
    fclose(fptr);
    gpuErrchk(cudaDeviceReset());
    return 0;
}