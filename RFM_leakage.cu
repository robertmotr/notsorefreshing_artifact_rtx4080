#include <stdint.h> 
#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <bits/stdc++.h> 
#include "hwcounters.h" // [hwcounters] hwcountersBegin, hwcountersEnd
#include "amap.h"       // [hwcounters] amapDecodePhysicalAddr
#include "rmspy.h"      // [hwcounters] rmspyGetPhysicalAddr, there when run with LD_PRELOAD=librmspy.so

#define PAGE_SIZE (MB(2))
#define GB(X) ((unsigned long)((X)*1024L*1024L*1024L))
#define MB(X) ((X)*1024L*1024L)
#define KB(X) ((X)*1024L)
#define warpSz 32 //*modified*
#define GPU_L2_CACHE_LINE_SIZE 128
#define TimeElements 1000
#define NUM_Elems_CacheBlock 32
#ifndef HammerIterations
#define HammerIterations 1000 // [4080] was the constant 1000 in kernel B's loop; build with -DHammerIterations=5000
#endif                        //        to keep B running for about 200 samples, as in the paper's Figure 5(c)
#define SnapshotPeriod 320    // [hwcounters] clock cycles between two snapshots of the counters, about 140 ns
#define gpuErrchk(ans) { gpuAssert((ans), __FILE__, __LINE__); }
static uint32_t* pages_2MB;
using namespace std;

inline void gpuAssert(cudaError_t code, const char *file, int line, bool abort=true)
{
        if (code != cudaSuccess)
        {
                fprintf(stderr,"GPUassert: %s %s %d\n", cudaGetErrorString(code), file, line);
                if (abort) exit(code);
        }
}

__device__ uint get_smid(void) 
{
     uint ret;
     asm("mov.u32 %0, %smid;" : "=r"(ret) );
     return ret;
}

__global__ void RFM_Timing(volatile uint32_t* BaseAddress,
                           volatile uint32_t* SecondaryAddress,
                           uint32_t* dummyVar,
                           uint32_t* times,
                           uint64_t* loopTimes,   // [hwcounters] out: %globaltimer before and after the sample loop [0],[1] and the hammer loop [2],[3]
                           uint32_t* loopClocks)  // [hwcounters] out: %clock before and after the sample loop
{
    if(blockIdx.x == 0)
    {   
        uint32_t start,end;
        uint32_t start1,end1;
        uint32_t temp=0;
        uint32_t dummySumReceiver=0;
        asm volatile("mov.u64 %0, %%globaltimer;" : "=l"(loopTimes[0])); // [hwcounters] the clock of the counters' snapshots, in ns
        asm volatile("mov.u32 %0, %%clock;" : "=r"(loopClocks[0]));      // [hwcounters]
        #pragma unroll 1
        for(int loopVar=0; loopVar<TimeElements;loopVar++)
        {
            asm volatile("mov.u32 %0, %%clock;" : "=r"(start));
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(BaseAddress)); 
            dummySumReceiver += temp;
            asm volatile("mov.u32 %0, %%clock;" : "=r"(end));
            
            times[loopVar] = (end - start);
            
            asm volatile("discard.global.L2 [%0], 128;" : "+l"(BaseAddress));            
        }
        asm volatile("mov.u32 %0, %%clock;" : "=r"(loopClocks[1]));      // [hwcounters]
        asm volatile("mov.u64 %0, %%globaltimer;" : "=l"(loopTimes[1])); // [hwcounters]
        *dummyVar += dummySumReceiver;
    }
    else
    { 
        int temp;
        uint64_t start,end;
        asm volatile("mov.u64 %0, %%globaltimer;" : "=l"(loopTimes[2])); // [hwcounters]
        for(int k=0; k <HammerIterations; k++)
        {    
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(SecondaryAddress));
            
            asm volatile ("discard.global.L2 [%0], 128;" : "+l"(SecondaryAddress));
            
        }                
        asm volatile("mov.u64 %0, %%globaltimer;" : "=l"(loopTimes[3])); // [hwcounters]
    }
}

// [hwcounters] Writes what counter run 1 to 13 counts, the way hwcountersBegin() wants it (hwcounters.h).
// Three perfmons see the timed block's traffic, and each counts one group of signals at a time:
//   fbpa0       its DRAM controller. A group's number depends on the chip, and for some on the channel.
//   fbpa0s<S>   the same controller, the chip's own perfmon.
//   ltc<U>s<N>  the L2 cache slice it goes through (an FBP has two L2 units, so unit 1 is that FBP's ltc1).
//               Its groups hold more than the twelve signals a perfmon can count, so they are picked by name.
// `hwcounters list NAME` gives a signal's perfmon and group. A run counts on two perfmons: with three,
// snapshots SnapshotPeriod apart lose records.
#define L2 "ltc2pm_ltc_lts_" // how the name of every L2 slice signal begins
bool counterSignals(int run, const amap_mapping_t* place, char* signals, size_t size)
{
    unsigned S = place->uHwSubPartition;    // memory chip of the DRAM controller
    unsigned P = place->uDramPseudoChannel; // half of that chip
    char slice[16];
    snprintf(slice, sizeof(slice), "ltc%us%u", (unsigned)(place->uHwLtc % 2), (unsigned)place->uLTCXbarSlice);

    switch(run)
    {
    // first perfmon | second perfmon
    case 1:  snprintf(signals, size, "fbpa0:0x39 fbpa0s%u:0x1", S); break;              // act_cmd, read_req, write_req            | dram_activates, actarb_activate, bank_hits
    case 2:  snprintf(signals, size, "fbpa0:0xfc fbpa0s%u:0x%x", S, 0xf+P); break;      // rfm_debug                               | precharge, refreshes, refsb, blocking_cycles, noreq, soft_abr, stall_cmd
    case 3:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0x8", 0x29+S, S); break;      // actarb_no_activate_*                    | rd_activates, wr_activates
    case 4:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0x4", 0x23+S+2*P, S); break;  // activate_vc0, _vc1, subpackets_exceeded | bank_hit_top_of_queue
    case 5:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0x9", 0x59+S, S); break;      // dramc_idle, actarb_idle                 | in_acpd, in_asr, in_pmacpd
    case 6:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0xd", 0x35+S, S); break;      // dramc_banks                             | blocking_wract
    case 7:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0x13", 0x46+S+2*P, S); break; // ac_wait, pr_wait                        | refsb_wait
    case 8:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0x1b", 0x4c+S, S); break;     // rw_wait                                 | pending_refresh_ctr
    case 9:  snprintf(signals, size, "fbpa0:0x%x fbpa0s%u:0x1", 0x71+S, S); break;      // refsb_bank_waiting_count                | dram_activates again, to compare with run 1
    case 10: 
        // reads the slice has outstanding at DRAM | dram_activates, to compare with the slice's reads
        snprintf(signals, size, "%s:" L2 "rd_requests_received,"
                 L2 "rd_requests_pending_div32[0]," L2 "rd_requests_pending_div32[1]," L2 "rd_requests_pending_div32[2],"
                 L2 "rd_requests_pending_div32[3]," L2 "rd_requests_pending_div32[4]," L2 "rd_requests_pending_div32[5]"
                 " fbpa0s%u:0x1", slice, S);
        break;
    case 11: 
        // how long DRAM took to return each read | the same
        snprintf(signals, size, "%s:" L2 "rd_requests_received,"
                 L2 "rdat_latency_128," L2 "rdat_latency_192," L2 "rdat_latency_256," L2 "rdat_latency_320," L2 "rdat_latency_384,"
                 L2 "rdat_latency_448," L2 "rdat_latency_512," L2 "rdat_latency_576," L2 "rdat_latency_640," L2 "rdat_latency_high"
                 " fbpa0s%u:0x1", slice, S);
        break;
    case 12: 
        // the slice's request line to DRAM | is the controller's read queue empty
        snprintf(signals, size, "%s:" L2 "ltc2fb_req_pvld," L2 "ltc2fb_req_prdy,"
                 L2 "ltc2fb_clean_and_dirty_pvld," L2 "ltc2fb_clean_and_dirty_prdy," L2 "request_src_unit_niso,"
                 L2 "cg_status[0]," L2 "cg_status[1]," L2 "cg_status[2]," L2 "iq_didt_level_throttle[0],"
                 L2 "iq_didt_level_throttle[1]," L2 "iq_didt_level_throttle[2]," L2 "iq_didt_level_throttle[3]"
                 " fbpa0s%u:0x7", slice, S);
        break;
    case 13: 
        // requests at the slice, its command stage stalls | is the controller's read queue full
        snprintf(signals, size, "%s:" L2 "request," L2 "request_active," L2 "hit," L2 "miss,"
                 L2 "request_rd_op," L2 "request_wr_op," L2 "request_inval_op," L2 "request_membar_op,"
                 L2 "cmd_bottleneck_active," L2 "cmd_bottleneck_input_stalled," L2 "cmd_bottleneck_output_stalled," L2 "unallocate"
                 " fbpa0s%u:0x1c", slice, S);
        break;
    default:
        return false;
    }
    return true;
}

int main(int argc, char *argv[])
{
    FILE* fptr;
    char line[100];

    int device = 0; // Assuming you want to query the first device
    cudaDeviceProp prop;
    cudaError_t err = cudaGetDeviceProperties(&prop, device);

    if (err != cudaSuccess) {
        std::cerr << "Error getting device properties: " << cudaGetErrorString(err) << std::endl;
        return -1;
    }

    int clockRateKHz;
    err = cudaDeviceGetAttribute(&clockRateKHz, cudaDevAttrClockRate, device);
    if (err != cudaSuccess) {
        std::cerr << "Error getting clock rate: " << cudaGetErrorString(err) << std::endl;
        return -1;
    }

    std::cout << "GPU Clock Frequency: " << clockRateKHz / 1000.0 << " MHz" << std::endl;

    uint32_t* dummy;
    uint32_t* dummy_host;
    uint32_t* times;
    uint32_t* times_host;

    if (argc < 3) {
        printf("Usage: %s <number>\n", argv[0]);
        return 1;
    }

    // Convert the second argument to an integer
    int first = atoi(argv[1]);
    int secondary = atoi(argv[2]);

    vector <uint32_t*> addresses;
    while(1) // [4080] this loop and the two statements after it (the paper's Algorithm 1) were commented out
    {
        uint32_t* temp;
        cudaError_t err = (cudaMalloc((void **)&temp,PAGE_SIZE));
        
        if(err != cudaSuccess)
        {
            //cudaFree(addresses[addresses.size()-1]);
            //addresses.pop_back();
            break;
        }
        addresses.push_back(temp);
    }

    for(int i=0; i<(addresses.size()-1);i++)
    {
        cudaFree(addresses[i]);
    }
    
    pages_2MB = addresses[addresses.size()-1];
    // [4080] was: gpuErrchk(cudaMalloc((void **) &pages_2MB,PAGE_SIZE));
    //        The last page is the page LastPagesEvaluaiton scans. With the plain cudaMalloc its block numbers did not carry over.
    uint32_t* f = &pages_2MB[first*32];
    uint32_t* s = &pages_2MB[secondary*32];

    gpuErrchk(cudaMalloc((void **) &dummy,sizeof(uint32_t)));
    gpuErrchk(cudaMalloc((void **) &times,TimeElements*sizeof(uint32_t)));

    // [hwcounters] from here to the kernel launch
    uint64_t* loopTimes;
    uint32_t* loopClocks;
    uint64_t loopTimes_host[4];
    uint32_t loopClocks_host[2];
    gpuErrchk(cudaMalloc((void **) &loopTimes,sizeof(loopTimes_host)));
    gpuErrchk(cudaMalloc((void **) &loopClocks,sizeof(loopClocks_host)));

    // argv[3] is the counter run, 1 to 13 (counterSignals). Without it nothing is counted, librmspy.so is not
    // needed and no extra file is written.
    bool counting = (argc > 3);
    if(counting)
    {
        // Where the two blocks are in the memory chips: librmspy.so knows a buffer's physical address, amap decodes it.
        hwcounters_options_t options = { 0 };
        char signals[1024];
        uint32_t* blocks[2] = { f, s };
        for(int i=0; i<2; i++)
        {
            uint64_t physicalAddress, contiguousBytes;
            amap_conf_t conf;
            amap_mapping_t place;
            if(rmspyGetPhysicalAddr == NULL || rmspyGetPhysicalAddr(blocks[i], &physicalAddress, &contiguousBytes) != 0)
            {
                printf("no physical address: run with LD_PRELOAD=librmspy.so\n");
                return 1;
            }
            if(amapDecodePhysicalAddr(physicalAddress, &conf, &place) != 0)
                return 1;
            printf("%s block %d: physical address 0x%lx, FBPA %lu, chip %lu, channel %lu, bank %lu, row %lu, column %lu, L2 unit %lu, slice %lu\n",
                   i == 0 ? "timed" : "hammered", i == 0 ? first : secondary, physicalAddress, place.uHwFbpa, place.uHwSubPartition,
                   place.uDramPseudoChannel, place.uDramBank, place.uDramRow, place.uDramColumn, place.uHwLtc, place.uLTCXbarSlice);
            if(i == 0)
            {
                options.uFbpMask = 1ULL << place.uHwFbpa; // count only on the FBP the timed block is on
                if(!counterSignals(atoi(argv[3]), &place, signals, sizeof(signals)))
                {
                    printf("the counter run is a number from 1 to 13\n");
                    return 1;
                }
            }
        }

        options.uPeriod = SnapshotPeriod;
        printf("counting: %s\n", signals);
        if(hwcountersBegin(signals, &options) != 0)
            return 1;
    }
    dummy_host = (uint32_t*) malloc(sizeof(uint32_t));
    times_host = (uint32_t*) malloc(TimeElements*sizeof(uint32_t));
        
    RFM_Timing<<<2,1>>>(f,
                        s,
                        dummy,
                        times,
                        loopTimes,   // [hwcounters]
                        loopClocks); // [hwcounters]

    cudaDeviceSynchronize();

    // [hwcounters] one line per snapshot, each with its time on the clock of loopTimes
    if(counting && hwcountersEnd("RFM_Leakage_counters.csv") != 0)
        return 1;
    gpuErrchk(cudaMemcpy(times_host,times,TimeElements*sizeof(uint32_t),cudaMemcpyDeviceToHost));
    gpuErrchk(cudaMemcpy(dummy_host,dummy,sizeof(uint32_t), cudaMemcpyDeviceToHost));
    
    printf("total time: %d\n",*dummy_host);

    // [hwcounters] When each sample began, on the clock of the counters. The sample loop is left as it was, so the
    // times are worked out from what it stores: sample i begins after i access times and i times the rest of an
    // iteration (discard, store, branch), which takes the same number of cycles every time.
    if(counting)
    {
        gpuErrchk(cudaMemcpy(loopTimes_host,loopTimes,sizeof(loopTimes_host),cudaMemcpyDeviceToHost));
        gpuErrchk(cudaMemcpy(loopClocks_host,loopClocks,sizeof(loopClocks_host),cudaMemcpyDeviceToHost));
        uint32_t loopCycles = loopClocks_host[1] - loopClocks_host[0];
        uint32_t accessCycles = 0;
        for(int i=0; i<TimeElements;i++)
            accessCycles += times_host[i];
        double restOfIteration = (double)(loopCycles - accessCycles) / TimeElements;
        double nsPerCycle = (double)(loopTimes_host[1] - loopTimes_host[0]) / loopCycles;
        double cyclesSoFar = 0;
        fptr = fopen("RFM_Leakage_sample_times.txt","w");
        for(int i=0; i<TimeElements+1;i++) // the last line is when the last sample was over
        {
            fprintf(fptr,"%lu\n",loopTimes_host[0] + (uint64_t)(cyclesSoFar * nsPerCycle + 0.5));
            if(i < TimeElements)
                cyclesSoFar += times_host[i] + restOfIteration;
        }
        fclose(fptr);
        printf("sample loop: from %lu to %lu ns, %u cycles, %.1f cycles per iteration besides the access\n",
               loopTimes_host[0], loopTimes_host[1], loopCycles, restOfIteration);
        printf("hammer loop: from %lu to %lu ns\n", loopTimes_host[2], loopTimes_host[3]);
    }
    fptr = fopen("RFM_Leakage_data.txt","w");
    for(int i=0; i<TimeElements;i++)
    {
        sprintf(line,"%d\n",times_host[i]);
        fputs(line, fptr);
    }
    fclose(fptr);
    
    cudaDeviceReset();
    return 0;
}
