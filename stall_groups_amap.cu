// stall_groups_amap     the scan of stall_groups.cu, which also writes where every block is in the memory chips
//
//     LD_PRELOAD=$GPU_TOOLS/build/librmspy.so ./stall_groups_amap     about 20 minutes on the RTX 4080
//                       (run_stall_groups_amap.sh runs it in results/stall_groups_amap)
//
// This file is stall_groups.cu plus the lines marked [amap]. Before the scan it asks librmspy.so for the
// physical address of every block of the page and decodes it with amap; both are in nv_gpu_tools. It writes
//   stall_groups.txt            one line per group, as stall_groups.cu writes it
//   stall_groups_topology.txt   one line per block: its group, its physical address, and where amap puts it:
//                               DRAM controller (FBPA), memory chip, channel, bank, row, column, L2 unit, L2 slice
// and prints for every group how many different L2 slices and DRAM banks its blocks are in.
//
// The kernel is RFM_leakage's: one thread times a block (the timed block) while another loads and
// discards a second block (the hammered block). The scan times the first block that is in no group yet
// and hammers every other ungrouped block in turn. A hammered block that makes one of the timed block's
// samples slower than SCAN_THRESHOLD goes into the timed block's group. This repeats until every block
// is in a group.
//
// Before the scan every block of the page is loaded and discarded once (DiscardPage). Without that the
// scan can miss blocks: at the start of a run some blocks stall nothing when they are hammered, so the
// scan leaves them out of their group and gives each one a group of its own.
//
// stall_groups.txt has one line per group: its block numbers, the timed block first. The RTX 4080 gives
// 32 groups of 512 blocks, each in exactly one L2 slice and in all 16 banks of one chip and channel.
// A stall_groups.txt that is already in the folder is continued, not replaced, so move it away before
// a new scan.
#include <stdint.h>
#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <map>
#include <bits/stdc++.h> 
#include "amap.h"   // [amap] amapDecodePhysicalAddr
#include "rmspy.h"  // [amap] rmspyGetPhysicalAddr, there when run with LD_PRELOAD=librmspy.so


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

#define TimeElements 10 // change: reduced from 1000 so each scan trial only times the first 10 iterations
#define NUM_Elems_CacheBlock 32
static uint32_t* pages_2MB;


__device__ uint get_smid(void) {

     uint ret;

     asm("mov.u32 %0, %smid;" : "=r"(ret) );

     return ret;

}


__global__ void RFM_Timing(volatile uint32_t* BaseAddress,
                           volatile uint32_t* SecondaryAddress,
                           uint32_t* dummyVar,
                           uint32_t* times)
{

    

    if(blockIdx.x == 0)
    {   
        uint32_t start,end;
        uint32_t start1,end1;
        uint32_t temp=0;
        uint32_t dummySumReceiver=0;
        // start1 = clock64();
        //asm volatile("mov.u32 %0, %%clock;" : "=r"(start1));
        #pragma unroll 1
        for(int loopVar=0; loopVar<TimeElements;loopVar++)
        {
            /* start = clock64();
            end = start;
            while(end - start < 7500)
            {
                end = clock64();
            }
            *dummyVar += end - start;   */
            //__threadfence();
            
            
            //asm volatile ("membar.gl;");
            asm volatile("mov.u32 %0, %%clock;" : "=r"(start));
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(BaseAddress)); 
            dummySumReceiver += temp;
            //asm volatile ("membar.gl;");
            asm volatile("mov.u32 %0, %%clock;" : "=r"(end));
            
            times[loopVar] = (end - start);
            
            asm volatile("discard.global.L2 [%0], 128;" : "+l"(BaseAddress));            
        }
        *dummyVar += dummySumReceiver;
        //end1 = clock64();

        //asm volatile("mov.u32 %0, %%clock;" : "=r"(end1));
        //printf("total time: %d\n",end1-start1);
        //*dummyVar = end1 - start1;
        
    }
    else
    { 
        int temp;
        uint64_t start,end;
        /* start = clock64();
        end = start;
        while(end - start < 5000 )
        {
            end = clock64();
        }
        *dummyVar += end - start;  */ 
        //#pragma unroll 1
        for(int k=0; k <1000; k++)
        {    
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(SecondaryAddress));
            
            asm volatile ("discard.global.L2 [%0], 128;" : "+l"(SecondaryAddress));
            
        }
        /* start = clock64();
        end = start;
        while(end - start < 5000 )
        {
            end = clock64();
        }
        *dummyVar += end - start; 
        for(int k=0; k <10; k++)
        {    
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(SecondaryAddress)); 
            
            asm volatile ("discard.global.L2 [%0], 128;" : "+l"(SecondaryAddress));
            
        }
        start = clock64();
        end = start;
        while(end - start < 5000 )
        {
            end = clock64();
        }
        *dummyVar += end - start; 
        for(int k=0; k <10; k++)
        {    
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(SecondaryAddress)); 
            
            asm volatile ("discard.global.L2 [%0], 128;" : "+l"(SecondaryAddress));
            
        }
        start = clock64();
        end = start;
        while(end - start < 5000 )
        {
            end = clock64();
        }
        *dummyVar += end - start; 
        for(int k=0; k <10; k++)
        {    
            asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(SecondaryAddress)); 
            
            asm volatile ("discard.global.L2 [%0], 128;" : "+l"(SecondaryAddress));
            
        } */
                
    }
}


// Loads every block of the page once and discards it from the L2 cache. main runs it once before the scan.
// Measured on the RTX 4080 (2026-12-04): at the start of a run some blocks put no load on their L2 slice,
// however long they are hammered, and behave like any other block after one pass of this loop. A run right
// after another run missed about 8300 of the 16384 blocks of a first page without the pass and none with
// it (six runs of six). On the last page up to 22 blocks were missed after the GPU had sat unused.
// The cause is not known. It is not just that the block is in the L2 cache: a block that was loaded on
// purpose and left there stalls as usual.
// The body is the timed loop of RFM_Timing: load, use of the loaded value, discard.
__global__ void DiscardPage(volatile uint32_t* page,
                            long numBlocks,
                            uint32_t* dummyVar,
                            uint32_t* times)
{
    uint32_t start,end;
    uint32_t temp=0;
    uint32_t dummySumReceiver=0;
    #pragma unroll 1
    for(long block=0; block<numBlocks; block++)
    {
        volatile uint32_t* BaseAddress = &page[block*NUM_Elems_CacheBlock];
        asm volatile("mov.u32 %0, %%clock;" : "=r"(start));
        asm volatile ("ld.volatile.global.u32 %0, [%1];" : "=r"(temp) : "l"(BaseAddress));
        dummySumReceiver += temp;
        asm volatile("mov.u32 %0, %%clock;" : "=r"(end));
        times[0] = (end - start);
        asm volatile("discard.global.L2 [%0], 128;" : "+l"(BaseAddress));
    }
    *dummyVar += dummySumReceiver;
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

    // change: no address argument needed anymore, the scan below covers every block itself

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
    //        That line gives pages_2MB a new page. The last page is the one LastPagesEvaluaiton and RFM_leakage use.
    // change: removed single fixed `f`/`s` pointers, each timed and hammered block gets its own pointer below

   
    gpuErrchk(cudaMalloc((void **) &dummy,sizeof(uint32_t)));
    gpuErrchk(cudaMalloc((void **) &times,TimeElements*sizeof(uint32_t)));
    dummy_host = (uint32_t*) malloc(sizeof(uint32_t));
    times_host = (uint32_t*) malloc(TimeElements*sizeof(uint32_t));
    
    // change: replaced the single pair of blocks with a scan that sorts every block of the page into groups
    // BEGIN AI CODE

    // Number of 128-byte blocks in the 2MB page
    #define SCAN_NUM_SECONDARY (PAGE_SIZE / (NUM_Elems_CacheBlock * sizeof(uint32_t)))
    // A sample of the timed block above this many clock cycles means the hammered block stalls it
    #define SCAN_THRESHOLD 10000
    // Launches per pair of blocks before deciding there is no stall: a pair that stalls
    // sometimes shows no slow sample in a launch
    #define SCAN_MAX_TRIALS 30

    // [amap] Where every block of the page is in the memory chips, worked out once before the scan:
    // librmspy.so gives each block's physical address, amap decodes it.
    vector<uint64_t> physicalAddress(SCAN_NUM_SECONDARY);
    vector<amap_mapping_t> place(SCAN_NUM_SECONDARY);
    for (long block = 0; block < (long)SCAN_NUM_SECONDARY; block++)
    {
        uint64_t contiguousBytes;
        amap_conf_t conf;
        if (rmspyGetPhysicalAddr == NULL ||
            rmspyGetPhysicalAddr(&pages_2MB[block*32], &physicalAddress[block], &contiguousBytes) != 0)
        {
            printf("no physical address: run with LD_PRELOAD=librmspy.so\n");
            return 1;
        }
        if (amapDecodePhysicalAddr(physicalAddress[block], &conf, &place[block]) != 0)
            return 1;
        if (block == 0)
            printf("page: physical address 0x%lx, %lu bytes physically consecutive from there\n",
                   physicalAddress[0], contiguousBytes);
    }

    // Before the scan: load and discard every block of the page once (DiscardPage, above). Without it
    // the scan can miss blocks. One launch, a few milliseconds.
    DiscardPage<<<1,1>>>(pages_2MB, SCAN_NUM_SECONDARY, dummy, times);
    gpuErrchk(cudaDeviceSynchronize());

    // Assumes that stalling goes both ways and carries over (if A stalls B and B stalls C, then A stalls C).
    // Then a block only has to be tested against the first block of a group, not against every block in it,
    // which keeps the scan from testing every block against every other block
    vector<bool> grouped(SCAN_NUM_SECONDARY, false);
    vector<vector<long>> groups;

    // change: on startup, load the groups a previous run already wrote and mark their blocks as grouped,
    // so a restart goes on from there instead of testing those blocks again
    FILE* resume_fptr = fopen("stall_groups.txt", "r");
    if (resume_fptr != NULL)
    {
        char resume_line[4096];
        while (fgets(resume_line, sizeof(resume_line), resume_fptr) != NULL)
        {
            vector<long> loaded_group;
            char* token = strtok(resume_line, ", \n");
            while (token != NULL)
            {
                long val = atol(token);
                loaded_group.push_back(val);
                grouped[val] = true;
                token = strtok(NULL, ", \n");
            }
            if (!loaded_group.empty())
            {
                groups.push_back(loaded_group);
            }
        }
        fclose(resume_fptr);
        printf("Resumed: loaded %zu groups from stall_groups.txt\n", groups.size());
    }
    if (groups.empty()) // [amap] a new scan: start the topology file with its column names
    {
        FILE* topology_fptr = fopen("stall_groups_topology.txt", "w");
        fprintf(topology_fptr, "%5s %5s %16s %4s %4s %7s %4s %5s %6s %7s %5s\n", "group", "block", "physical_address",
                "FBPA", "chip", "channel", "bank", "row", "column", "L2_unit", "slice");
        fclose(topology_fptr);
    }

    for (long timed_block = 0; timed_block < (long)SCAN_NUM_SECONDARY; timed_block++)
    {
        if (grouped[timed_block]) continue; // already in an earlier group

        vector<long> group;
        group.push_back(timed_block);
        grouped[timed_block] = true;

        uint32_t* timed_ptr = &pages_2MB[timed_block*32];

        for (long hammered_block = timed_block + 1; hammered_block < (long)SCAN_NUM_SECONDARY; hammered_block++)
        {
            if (grouped[hammered_block]) continue; // already in another group, skip testing it again

            uint32_t* hammered_ptr = &pages_2MB[hammered_block*32];
            bool stalled = false;

            for (int trial = 0; trial < SCAN_MAX_TRIALS && !stalled; trial++)
            {
                RFM_Timing<<<2,1>>>(timed_ptr,
                                    hammered_ptr,
                                    dummy,
                                    times);

                cudaDeviceSynchronize();
                gpuErrchk(cudaMemcpy(times_host,times,TimeElements*sizeof(uint32_t),cudaMemcpyDeviceToHost));

                for (int i = 0; i < TimeElements; i++)
                {
                    if (times_host[i] > SCAN_THRESHOLD)
                    {
                        stalled = true;
                        break;
                    }
                }
            }

            if (stalled)
            {
                group.push_back(hammered_block);
                grouped[hammered_block] = true;
            }
        }

        // [amap] The group's blocks with their place in the memory chips, one per line, and how many
        // different L2 slices and DRAM banks they are in.
        set<pair<unsigned long, unsigned long>> slices;                                  // (L2 unit, slice)
        set<tuple<unsigned long, unsigned long, unsigned long, unsigned long>> banks;    // (FBPA, chip, channel, bank)
        FILE* topology_fptr = fopen("stall_groups_topology.txt", "a");
        for (long b : group)
        {
            // same column widths as the header line
            fprintf(topology_fptr, "%5zu %5ld %#16lx %4lu %4lu %7lu %4lu %5lu %6lu %7lu %5lu\n", groups.size(), b,
                    physicalAddress[b], place[b].uHwFbpa, place[b].uHwSubPartition, place[b].uDramPseudoChannel,
                    place[b].uDramBank, place[b].uDramRow, place[b].uDramColumn, place[b].uHwLtc, place[b].uLTCXbarSlice);
            slices.insert(make_pair(place[b].uHwLtc, place[b].uLTCXbarSlice));
            banks.insert(make_tuple(place[b].uHwFbpa, place[b].uHwSubPartition, place[b].uDramPseudoChannel, place[b].uDramBank));
        }
        fclose(topology_fptr);

        printf("Group %zu: timed block %ld, %zu blocks, L2 slices %zu, banks %zu\n", groups.size(), timed_block,
               group.size(), slices.size(), banks.size()); // [amap] was without the last two numbers
        fflush(stdout); // shown at once, also when the output goes to a file or a pipe
        groups.push_back(group);

        // change: append this group to the output file immediately, so progress survives a stop/restart
        FILE* append_fptr = fopen("stall_groups.txt", "a");
        for (size_t i = 0; i < group.size(); i++)
        {
            fprintf(append_fptr, "%ld", group[i]);
            if (i + 1 < group.size()) fprintf(append_fptr, ", ");
        }
        fprintf(append_fptr, "\n");
        fclose(append_fptr);
    }

    // END AI CODE
    
    cudaDeviceReset();
    return 0;

    
}
