// stall_groups      sorts the blocks of the last free 2 MB page into groups of blocks that stall each other
//
//     ./stall_groups    about 20 minutes on the RTX 4080; writes stall_groups.txt
//                       (run_stall_groups.sh runs it in results/stall_groups)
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
// 32 groups of 512 blocks. A stall_groups.txt that is already in the folder is continued, not replaced,
// so move it away before a new scan.
#include <stdint.h>
#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <map>
#include <bits/stdc++.h> 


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

        printf("Group %zu: timed block %ld, %zu blocks\n", groups.size(), timed_block, group.size());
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
