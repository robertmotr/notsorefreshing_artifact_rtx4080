#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <map>
#include <bits/stdc++.h> 

//#include "helper.h"
//#include "definitions.h"
//#include "EvictionSetGenerator.cuh"
#include "definitions.h"
using namespace std;
#define NumberofTimingEvents 250

#define EvictionBufferSize MB(20)
#define EvictionNumbers numHashedAddr
#define TimeElements 1000
#define MessageLength 2
#define NUM_STREAMS 2
static dataType* pages_2MB;
static dataType *d_refresh_v;
static dataType *evictionset;
static dataType *evictionset_1;
static dataType *d_sum;
static double *d_ticks;
static double *h_ticks;

static dataType* timesDev;
static dataType* timesHost;
static dataType* dummyHost;
static dataType* dummyDev;




static void init_uint64_t_chase_Modified(dataType *array, size_t size)
{
    dataType num_elem = size / sizeof(unsigned int);
    dataType i;

   
    for (i = 0; i < num_elem; i++) {
        array[i] = (dataType)-1;
    }
}

vector <pair<dataType*, uint64_t>> CreateMemPool()
{
    vector <pair<dataType*, uint64_t>> Addrs;
    size_t free, total;
    char line[100];
    FILE* fptr;
    gpuErrchk(cudaMemGetInfo(&free, &total));
    
    //int free_2MB_chunks = free / (UVM_Chunk_Size);
    //free = free*0.6;
    int number_of_2MB_pages = (EvictionBufferSize)/(UVM_Chunk_Size);
    int number_of_Cache_blocks = ((UVM_Chunk_Size)/(GPU_L2_CACHE_LINE_SIZE));
    int number_of_4KB_pages = ((UVM_Chunk_Size) / (PAGE_SIZE));
    int number_of_elements_4KB_page = (PAGE_SIZE)/sizeof(dataType);
    int number_elements_in_cache_block = ((GPU_L2_CACHE_LINE_SIZE)/(sizeof(dataType)));

    //pages_2MB = (dataType **) malloc(number_of_2MB_pages * sizeof(pages_2MB[0]));

    uint64_t  phy_addr = 0;//GetPhysicalAddress_KernelLog(); // just to clean kernel messages
    dataType *temp_chunk_holder;
    dataType *temp_page_holder;
    uint64_t temp_phy_addr;
    gpuErrchk(cudaMallocManaged((void **) &pages_2MB, EvictionBufferSize ));
    
    fptr = fopen("va_pa.txt","w");
    //printf("number_of_2MB_pages %d\n", number_of_2MB_pages);
    

    for(int i=0; i<number_of_2MB_pages; i++)
    {
        temp_chunk_holder = pages_2MB + i*(MB(2)/sizeof(4));
        gpuErrchk(cudaMemPrefetchAsync(temp_chunk_holder, MB(2), 0 , 0));

        
        phy_addr = 0;//GetPhysicalAddress_KernelLog();
        sprintf(line,"0x%llx | 0x%llx\n", phy_addr, temp_chunk_holder);
        fputs(line, fptr);
        for(uint64_t k = 0; k < number_of_Cache_blocks; k++ )
        {
            temp_page_holder = temp_chunk_holder + k * number_elements_in_cache_block;
            temp_phy_addr = phy_addr + k * GPU_L2_CACHE_LINE_SIZE; 
            
            Addrs.push_back(make_pair(temp_page_holder, temp_phy_addr));
            
        }
    }
    fclose(fptr);
    return Addrs;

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

__device__ uint get_smid(void) {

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
                
                /* while(clock() - tr < 250){}
                dummySumReceiver += tr; */
                clock_t tr = clock();
                while(clock() - tr < 500){}
                dummySumReceiver += tr;
                __threadfence();
                if(threadIdx.x == 0)
                {
                    //asm volatile ("membar.gl;");
                    asm volatile("mov.u32 %0, %%clock;" : "=r"(start));//start = clock();
                    asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(nxtIdx) : "l"(SpyAddress)); //nxtIdx = SpyAddress[nxtIdx];
                    dummySumReceiver += nxtIdx;
                    //asm volatile ("membar.gl;");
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
            /* dataType* p0 = SpyAddress + 2888*32;
            dataType* p1 = SpyAddress + 5376*32;
            dataType* p2 = SpyAddress + 2*32;
            volatile dataType* p3 = SpyAddress + 34*32;
            dataType index0;
            
            dataType index2;
            dataType index3; */
            dataType index1;
            int counter = 0;
            while(i<mesLen)
            {
                if(message[i] == '1')
                {
                    for(int k=0; k <100000; k++)
                    {    
                        //asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(index0) : "l"(p0)); 
                        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(index1) : "l"(TrojanAddress)); 
                        //asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(index2) : "l"(p1)); 
                        //asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(index3) : "l"(p3)); 
                        //dummySumSender += index0;     
                        //asm volatile ("membar.gl;");               
                        //asm volatile ("discard.global.L2 [%0], 128;" : "+l"(p0));
                        asm volatile ("discard.global.L2 [%0], 128;" : "+l"(TrojanAddress));
                        //asm volatile ("discard.global.L2 [%0], 128;" : "+l"(p1));
                        //asm volatile ("discard.global.L2 [%0], 128;" : "+l"(p3));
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
        //asm volatile ("membar.gl;");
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
            //cudaFree(addresses[addresses.size()-1]);
            //addresses.pop_back();
            break;
        }
        addresses.push_back(temp);
        c++;
    }
    //printf("c: %d\n",c);
    for(int i=0; i<(addresses.size()-2);i++)
    {
        cudaFree(addresses[i]);
        //addresses.pop_back();
    }
    receiver_page = addresses[addresses.size()-1];
    receiver = receiver_page;
    sender = receiver_page; // [4080] was addresses[addresses.size()-2]. Same page for both addresses,
                            // so the block numbers printed here can be given to RFM_leakage.
    // Convert the second argument to an integer
    

    cudaStream_t streams[NUM_STREAMS];
    
    //vector <pair<dataType*, uint64_t>> Addrs_uint64_t;
    //Addrs_uint64_t = CreateMemPool();
    //printf("receiver's address: 0x%llx\n",receiver);
    //printf("sender's address:   0x%llx\n",sender);

    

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

    /* for(int ix=0; ix<NUM_STREAMS; ix++)
        {
            cudaStreamCreate(&streams[ix]); 
            Communication<<<2-ix,1 ,0,streams[ix]>>>(sender + 7112*32,
                                                    receiver + 0*32,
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
            /* sprintf(line,"%d\n",times_host[i]);
            fputs(line, fptr); 
        }
        
        sum = sum/350.0;
        //printf("%d %f\n",Rowcollisions[i],sum);
        printf("%f\n", sum); 
    return 0; */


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
            /* sprintf(line,"%d\n",times_host[i]);
            fputs(line, fptr); */
        }
        
        sum = sum/350.0;
        fprintf(rfmFile,"%d %f\n",Rowcollisions[i],sum); // [4080]
        if(sum>3000.0)
            printf("%d\n",Rowcollisions[i]);
        //fclose(fptr);
        
    
        //fclose(fptr);
    }
    

    fclose(rfmFile); // [4080]
    cudaDeviceReset();
    return 0;

    
}
