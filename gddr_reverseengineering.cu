#include <cuda.h>
#include <cuda_runtime.h>
#include <curand_kernel.h>
#include <stdbool.h>
#include <cuda_profiler_api.h>
#include <vector>
#include <map>
#include <bits/stdc++.h> 

//#include "helper.h"
#include "definitions.h"
//#include "gpuFunctDefinitions.cuh"



#define NumberofTimingEvents 250
#define MemAmount (GB(2))
#define ThresholdBankConflict 725//560


using namespace std;
static dataType* pages_2MB;

static dataType* timesDev;
static dataType* timesHost;
static dataType* dummyHost;
static dataType* dummyDev;


static dataType *d_sum;
static dataType *d_refresh_v;
static double *d_ticks;
static double *h_ticks;
dataType *vector_b;
static dataType L2Size = 0;
map<int, vector<uint64_t> > functions;
vector <std::vector<uint64_t>> sets;
vector<uint64_t> *addressBitMasksForBanks;
vector<uint64_t> *AddressHashFunctions;
vector<vector<uint64_t>*> *physicalAddresses;



long long unsigned int GetPhysicalAddress_KernelLog(void)
{
    FILE *fp;
    char kernel_log[MAX_BUF];
    char password[] = "1";
    char command[MAX_BUF] = "echo %s | sudo -S dmesg -c\n";
    
    // Construct the command
    //sprintf(command, COMMAND_STR);

    // Open the command for reading
    fp = popen(command, "r");
    if (fp == NULL) {
        printf("Failed to run command\n");
        exit(1);
    }

    // Read the output a line at a time
    while (fgets(kernel_log, MAX_BUF, fp) != NULL) {
        //printf("%s", kernel_log);
    }

    //printf("%s", kernel_log);

    // Close the pipe
    pclose(fp);
    
    char *substr = SUB_STRING;
    char *result = strstr(kernel_log, substr);
    int index;
    if (result) {
        index = result - kernel_log;
        //printf("Substring found at index: %d\n", index);
    } else {
        //printf("No Physical address found!\n");
        return 1;//error code
    }
    //printf("len: %d\n",strlen(path));
    int len_hex = (strlen(kernel_log) - (index));
    char *hex = (char*) malloc(sizeof(char)*len_hex);
    strncpy(hex, kernel_log + (index), len_hex);
    hex[len_hex - 1] = '\0';

    char *ptr;
    long long unsigned int decimal = strtol(hex, &ptr, HEX_BASE);

    return decimal;
}

vector<uint64_t>* getRandomIndices(uint64_t len, uint64_t nIndices) {
  vector<uint64_t> *randomIndices = new vector<uint64_t>();
  vector<uint64_t> allIndices;
  for(uint64_t i = 0; i < len; i++) {
    allIndices.push_back(i);
  }

  random_shuffle(allIndices.begin(), allIndices.end());

  for(uint64_t i = 0; i < nIndices && i < len; i++) {
    randomIndices->push_back(allIndices[i]);
  }

  return randomIndices;
}



static inline int countBits(long x) {
    int sum = 0;
    while(x != 0) {
        sum++;
        x ^= (x&-x);
    }
    return sum;
}


int device_init()
{

    gpuErrchk(cudaMalloc((void **) &timesDev,NumberofTimingEvents*sizeof(dataType)));
    timesHost = (dataType*) malloc(NumberofTimingEvents * sizeof(dataType));

    gpuErrchk(cudaMalloc((void **) &dummyDev,sizeof(dataType)));
    dummyHost = (dataType*) malloc(sizeof(dataType));


    return 0;
}

int device_max_bit()
{
    size_t free, total;
    gpuErrchk(cudaMemGetInfo(&free, &total));
    printf("Total size 0x%llx\n", total);
    printf("Free size 0x%llx\n", free);

    /* Find highest bit set in total size */
    for (int i = sizeof(size_t) * 8 - 1; i >=0; i--) {
        if (total & (1ULL << i))
            return i;
    }

    return -1;
}

int device_min_bit()
{
    return log2(GPU_L2_CACHE_LINE_SIZE);
}

vector <pair<dataType*, uint64_t>> CreateMemPool()
{
    vector <pair<dataType*, uint64_t>> Addrs;
    size_t free, total;
    char line[100];
    FILE* fptr;
    gpuErrchk(cudaMemGetInfo(&free, &total));
    int number_of_2MB_pages = (MemAmount)/(UVM_Chunk_Size);
    int number_of_Cache_blocks = ((UVM_Chunk_Size)/(GPU_L2_CACHE_LINE_SIZE));
    int number_of_4KB_pages = ((UVM_Chunk_Size) / (PAGE_SIZE));
    int number_of_elements_4KB_page = (PAGE_SIZE)/sizeof(dataType);
    int number_elements_in_cache_block = ((GPU_L2_CACHE_LINE_SIZE)/(sizeof(dataType)));


    uint64_t  phy_addr = GetPhysicalAddress_KernelLog(); // just to clean kernel messages
    dataType *temp_chunk_holder;
    dataType *temp_page_holder;
    uint64_t temp_phy_addr;
    
    fptr = fopen("va_pa.txt","w");
    gpuErrchk(cudaMallocManaged((void **) &pages_2MB, number_of_2MB_pages* MB(2) ));

    for(int i=0; i<number_of_2MB_pages; i++)
    {
        temp_chunk_holder = pages_2MB + i*((MB(2))/sizeof(dataType));
        gpuErrchk(cudaMemPrefetchAsync(temp_chunk_holder, MB(2), 0 , 0));

        
        phy_addr = GetPhysicalAddress_KernelLog();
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

//Check if the found masks are correct
void CheckMasks(vector <pair<dataType*, uint64_t>> &Addrs_uint64_t,double threshold)
{
    dataType* baseuint64_t = Addrs_uint64_t[0].first;
    uint64_t baseAddres = Addrs_uint64_t[0].second;
    FILE* fptr;
    char line[100];
    double tm;
    uint64_t masks[] = {
                        0x4c100800,
                        0x9f0800,
                        0x2322a000,
                        0x24015500,
                        0x28ea0000,
                        0x51812800,
                        0x8086a400,
};
     int num = (sizeof(masks))/sizeof(uint64_t);
    printf("Number of masks checked: %lld\n",num);
    uint64_t maskRes[num];

    for(int i=0; i<num;i++)
    {
        maskRes[i] = xorBits(baseAddres & masks[i]);
        printf("maskRes: %d",maskRes[i]);
    }        
    printf("\n");   

    int counter = 0;
    int correct = 0;
    int tempC;
    printf("Num of collected addresses: %d\n",Addrs_uint64_t.size());
    set <int> Indexes;
    fptr = fopen("checked_addresses.txt","w");
    int firstIteration=0;
    for(uint64_t i=0; i<Addrs_uint64_t.size(); i=i+1){
        tempC = 0;
        uint64_t PhysicalAddress = Addrs_uint64_t[i].second;

        for(int k=0; k<num;k++)
        {
            uint64_t r= xorBits(PhysicalAddress & masks[k]);
            if( (xorBits(PhysicalAddress & masks[k]) == maskRes[k]) )
                tempC++;
        } 

        if(tempC == num)
        {
            if((tm = MeasureAccessTime(baseuint64_t,Addrs_uint64_t[i].first,timesDev,timesHost,dummyHost,dummyDev)) >= threshold)
            {
                correct += 1;
                
            }
            
            counter += 1;
        }
        

        if(counter == 300000 && firstIteration==1)
            break;

        if(counter == 10000 && firstIteration==0)
        {
            counter = 0;
            i=0;
            correct=0;
            firstIteration=1;
        }
    }
    fclose(fptr);
    printf("Correctness of the masks: %d %d  %f\n",correct, counter, 100*(float)(correct)/(float)(counter));

}


std::vector <uint64_t> find_function(int bits, int uint64_t_bit, int align_bit);
std::vector<double> prob_function(std::vector <uint64_t> masks, int align_bit);
char *name_bits(uint64_t mask);

vector <vector <pair<dataType*, uint64_t>>> GroupdAdresseswithDistribution(vector <pair<dataType*, uint64_t>> &Addrs_uint64_t,
                                                                            double threshold,
                                                                            float distributionPercent,
                                                                            int NumberPerDistro) 
{
    set<int> AddedIndexes;
    vector <vector <pair<dataType*, uint64_t>>> new_address_groups;
    vector <vector <int>> IndexGroups;
    set <int> CheckedIndex;
    FILE* fptr;
    char line[100];
    int offset = ((float) Addrs_uint64_t.size() * (distributionPercent))/100;
    offset = ((int)offset/(int)8) * (int)8;
    printf("offset: %d\n",offset);
    vector <double> times_record;


    for(int i=8; i<Addrs_uint64_t.size();i = i+1)
    {
        vector <pair<dataType*, uint64_t>> temp_address_group;
        vector <int> temp_indexgroups;
        bool group_found = false;
        double maxTime=0.0;
        int maxGroup;
        if(AddedIndexes.find(i) != AddedIndexes.end())
        {
            continue;
        }
        if(new_address_groups.size() == ExpectedNumberofBanks)
            break;
        for(int bankIndex=0; bankIndex<new_address_groups.size();bankIndex++)
        {
            vector<uint64_t>* randomIndexes = getRandomIndices(new_address_groups[bankIndex].size(), 40);
            int tempC=0;
            double TimeSum = 0.0;
            int RandomIndexSize = randomIndexes->size();
            for(int k=0; k<RandomIndexSize; k++)
            {
                double time = MeasureAccessTime(Addrs_uint64_t[i].first,new_address_groups[bankIndex][k].first,timesDev,timesHost,dummyHost,dummyDev);

                TimeSum = TimeSum + time;
                if(time >= threshold)
                    tempC++;
            }
            
                if(tempC >=RandomIndexSize-32) 
                {
                    maxTime = TimeSum;
                    maxGroup = bankIndex;
                    group_found = true;
                }
        }
        if(group_found)
        {
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i].first,Addrs_uint64_t[i].second));
            /* new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+1].first,Addrs_uint64_t[i+1].second));
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+2].first,Addrs_uint64_t[i+2].second));
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+3].first,Addrs_uint64_t[i+3].second));
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+4].first,Addrs_uint64_t[i+4].second));
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+5].first,Addrs_uint64_t[i+5].second));
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+6].first,Addrs_uint64_t[i+6].second));
            new_address_groups[maxGroup].push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[i+7].first,Addrs_uint64_t[i+7].second)); */
            
            
            AddedIndexes.insert(i);
            /* AddedIndexes.insert(i+1);
            AddedIndexes.insert(i+2);
            AddedIndexes.insert(i+3);
            AddedIndexes.insert(i+4);
            AddedIndexes.insert(i+5);
            AddedIndexes.insert(i+6);
            AddedIndexes.insert(i+7); */

            IndexGroups[maxGroup].push_back(i);
            /* IndexGroups[maxGroup].push_back(i+1);
            IndexGroups[maxGroup].push_back(i+2);
            IndexGroups[maxGroup].push_back(i+3);
            IndexGroups[maxGroup].push_back(i+4);
            IndexGroups[maxGroup].push_back(i+5);
            IndexGroups[maxGroup].push_back(i+6);
            IndexGroups[maxGroup].push_back(i+7); */

            
        }
        else if(!group_found && new_address_groups.size()<ExpectedNumberofBanks)
        {
            printf(" %d forms a group & %d groups\n",i,new_address_groups.size());
            CheckedIndex.clear();

            int starting_kkk = i;
            if(i%8 != 0)
                starting_kkk=i-2;
            int caught_kkk = 0;
            for(int kkk=starting_kkk; kkk < Addrs_uint64_t.size(); kkk = kkk + 1)
            {
                if(CheckedIndex.find(kkk) != CheckedIndex.end())
                    continue;
                

                double time = MeasureAccessTime(Addrs_uint64_t[i].first,Addrs_uint64_t[kkk].first,timesDev,timesHost,dummyHost,dummyDev);
                
                CheckedIndex.insert(kkk);
                /* CheckedIndex.insert(kkk+1);
                CheckedIndex.insert(kkk+2);
                CheckedIndex.insert(kkk+3);
                CheckedIndex.insert(kkk+4);
                CheckedIndex.insert(kkk+5);
                CheckedIndex.insert(kkk+6);
                CheckedIndex.insert(kkk+7);  */

                if((time > threshold))
                {
                    caught_kkk++;
                    times_record.push_back(time);
                    
                    //printf("Time: %f | %d added to %d\n",maxTime,kkk, i);
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk].first,Addrs_uint64_t[kkk].second));
                    /* temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+1].first,Addrs_uint64_t[kkk+1].second));
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+2].first,Addrs_uint64_t[kkk+2].second));
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+3].first,Addrs_uint64_t[kkk+3].second));
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+4].first,Addrs_uint64_t[kkk+4].second));
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+5].first,Addrs_uint64_t[kkk+5].second));
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+6].first,Addrs_uint64_t[kkk+6].second));
                    temp_address_group.push_back(pair<dataType*, uint64_t>(Addrs_uint64_t[kkk+7].first,Addrs_uint64_t[kkk+7].second)); */
                    

                    AddedIndexes.insert(kkk);
                    /* AddedIndexes.insert(kkk+1);
                    AddedIndexes.insert(kkk+2);
                    AddedIndexes.insert(kkk+3);
                    AddedIndexes.insert(kkk+4);
                    AddedIndexes.insert(kkk+5);
                    AddedIndexes.insert(kkk+6);
                    AddedIndexes.insert(kkk+7); */

                    temp_indexgroups.push_back(kkk);
                    /* temp_indexgroups.push_back(kkk+1);
                    temp_indexgroups.push_back(kkk+2);
                    temp_indexgroups.push_back(kkk+3);
                    temp_indexgroups.push_back(kkk+4);
                    temp_indexgroups.push_back(kkk+5);
                    temp_indexgroups.push_back(kkk+6);
                    temp_indexgroups.push_back(kkk+7);  */
                }

                if(caught_kkk >= NumberPerDistro)
                {
                    kkk = kkk + offset;
                    caught_kkk = 0;
                }

            }
            new_address_groups.push_back(temp_address_group);
            IndexGroups.push_back(temp_indexgroups);
        }
        printf("2MB Grouping - Done: %d %d  %.1f\r", new_address_groups.size(), (float)((i) * 100)/(float)(Addrs_uint64_t.size()));// - AddedIndexes.size()));
        fflush(stdout);
        
    }

    int NumberofBanks = new_address_groups.size();
    printf("\nNumber of Index groups: %d\n",NumberofBanks );
    fptr = fopen("index_groups.txt","w");
    
    for(int x=0; x<NumberofBanks; x++)
    {
        printf("new_address_groups[%d].size: %d\n",x,new_address_groups[x].size());

        for(int k=0; k<IndexGroups[x].size();k++)
        {
            sprintf(line,"%d %f\n", IndexGroups[x][k], times_record[k]);
            fputs(line, fptr);
        }
        sprintf(line,"------------------------------------\n\n");
        fputs(line, fptr);
    }
    fclose(fptr);

    return new_address_groups;
}




int main()
{
    int ret;
    int max_bit, min_bit;

    size_t free, total;
    vector <pair<dataType*, uint64_t>> Addrs_uint64_t;

    //Allocate contiguous memory
    Addrs_uint64_t = CreateMemPool();
    gpuErrchk(cudaMemGetInfo(&free, &total));

    printf("Total size 0x%llx\n", total);
    printf("Free size 0x%llx\n", free);
    ret = device_init();
    if(ret < 0)
    {
        fprintf(stderr, "Init failed\n");
        return -1;
    }

    double threshold = ThresholdBankConflict*1.0;
    FILE* fptr;
    char line[100];
   
   vector <vector <pair<dataType*, uint64_t>>> new_address_groups;

   //Collect addresses distributed over the allocated memory
   new_address_groups = GroupdAdresseswithDistribution(Addrs_uint64_t,threshold,4,16);

    int NumberofBanks = new_address_groups.size();
    for(int i=0; i<NumberofBanks;i++)
    {
        vector<uint64_t> temp;
        for(int k=0; k<new_address_groups[i].size();k++)
        {
            temp.push_back(new_address_groups[i][k].second);
        }
        sets.push_back(temp);
    }

    std::map<int, std::vector<double> > prob;
    for (int bits = 1; bits <= MAX_XOR_BITS; bits++) {
        functions[bits] = find_function(bits, POINTER_SIZE, ADDRESS_ALIGNMENT);
        prob[bits] = prob_function(functions[bits], ADDRESS_ALIGNMENT);
        printf("Done:%.1f\r", (((float)bits*100)/(float)(MAX_XOR_BITS)) );
        fflush(stdout);
    }

    std::vector <uint64_t> false_positives;
    for (int bits = 1; bits <= MAX_XOR_BITS; bits++) {
        for (int j = 0; j < prob[bits].size(); j++) {
            if (prob[bits][j] <= 0.01 || prob[bits][j] >= 0.99) {
                // false positives, this bits are always 0 or 1
                false_positives.push_back(functions[bits][j]);
                //logDebug("False positive function: %s\n", name_bits(functions[bits][j]));
            }
        }
    }
    physicalAddresses =  new vector<vector<uint64_t>*>();;
    for(int i=0; i<ExpectedNumberofBanks; i++)
    {
    vector<uint64_t> * temp_physicalAddr_vector = new vector<uint64_t>();

        for(size_t k=0; k<new_address_groups[i].size(); k++)
        {
        temp_physicalAddr_vector->push_back(new_address_groups[i][k].second);
        //printf("0x%llx\n",(*temp_physicalAddr_vector)[k]);
        //physicalAddresses[i].push_back();
        }
    physicalAddresses->push_back(temp_physicalAddr_vector);
    }
    AddressHashFunctions  =new vector <uint64_t>();
    addressBitMasksForBanks = new vector<uint64_t>();
    
   

    for(auto const &pair : functions )
    {   
        //printf("Num:(%d-bit) %d\n",pair.first, pair.second.size());
        
        for(int i=0;i<pair.second.size();i++)
        {
            AddressHashFunctions->push_back(pair.second[i]);    
            
            printf("0x%llx,\n",pair.second[i]);
        }
    }

    
    // optimize functions -> remove all, that are combinations of others
    std::map<int, std::vector<uint64_t> > duplicates;

    // get dimensions
    uint64_t rows = 0, cols = 0;
    // find number of functions, highest bit and lowest bit
    for (int bits = 1; bits <= MAX_XOR_BITS; bits++) {
        rows += functions[bits].size();
        for (uint64_t f : functions[bits]) {
            if (f > cols) cols = f;
        }
    }
    cols = (int) (std::log2(cols) + 0.5) + 1;

    // allocate matrix
    int **matrix = new int *[rows];
    for (int r = 0; r < rows; r++) {
        matrix[r] = new int[cols];
    }

    // build matrix
    int r = 0;
    for (int bits = 1; bits <= MAX_XOR_BITS; bits++) {
        for (uint64_t f : functions[bits]) {

            for (int b = 0; b < cols; b++) {
                matrix[r][cols - b - 1] = (f & (1ul << b)) ? 1 : 0;
            }
            r++;
        }
    }

    // transpose matrix
    int **matrix_t = new int *[cols];
    for (int r = 0; r < cols; r++) {
        matrix_t[r] = new int[rows];
    }
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            matrix_t[j][i] = matrix[i][j];
        }
    }

    int i = 0;
    int j = 0;
    int t_rows = cols;
    int t_cols = rows;
    std::vector<int> jb;
    // gauss-jordan
    while (i < t_rows && j < t_cols) {

        // get value and index of largest element in current column j
        int max_v = -9999, max_p = 0;
        for (int p = i; p < t_rows; p++) {
            if (matrix_t[p][j] > max_v) {
                max_v = matrix_t[p][j];
                max_p = p;
            }
        }
        if (max_v == 0) {
            // column is zero, goto next
            j++;
        } else {
            // remember column index
            jb.push_back(j);
            // swap i-th and max_p-th row
            int *temp_row = matrix_t[i];
            matrix_t[i] = matrix_t[max_p];
            matrix_t[max_p] = temp_row;

            // subtract multiples of the pivot row from all other rows
            for (int k = 0; k < t_rows; k++) {
                if (k == i) continue;
                int kj = matrix_t[k][j];
                for (int p = j; p < t_cols; p++) {
                    matrix_t[k][p] ^= kj & matrix_t[i][p];
                }
            }
            i++;
            j++;
        }
    }

    std::cout << "reduced to " << jb.size() << " functions" << std::endl;

    // remove duplicates
    r = 0;
    for (int bits = 1; bits <= MAX_XOR_BITS; bits++) {
        for (uint64_t f : functions[bits]) {
            if (std::find(jb.begin(), jb.end(), r) == jb.end()) {
                duplicates[bits].push_back(f);
            }
            r++;
        }
    }

    for (int i = 0; i < rows; i++) {
        delete[] matrix[i];
    }
    delete[] matrix;

    // display found functions
    for (int bits = 1; bits <= MAX_XOR_BITS; bits++) {
        //printf("printing...\n");
        for (int i = 0; i < functions[bits].size(); i++) {

            bool show = true;
            for (int fp = 0; fp < false_positives.size(); fp++) {
                if ((functions[bits][i] & false_positives[fp]) == false_positives[fp]) {
                    show = false;
                    break;
                }
            }
            show = true;
            if (!show) continue;

            for (int dup = 0; dup < duplicates[bits].size(); dup++) {
                if (functions[bits][i] == duplicates[bits][dup]) {
                    show = false;
                };
            }
            if (!show)
                continue;

            //printf("bits %d %s (Correct: %d%%)\n",bits, name_bits(functions[bits][i]),
            //       (int) (100 - fabs(0.5 - prob[bits][i]) * 200));
            printf("0x%llx,\n",functions[bits][i]);
        }
    }

    return 0;
}

char *name_bits(uint64_t mask) {
    static char name[256], bn[8];
    strcpy(name, "");
    for (int i = 0; i < sizeof(uint64_t) * 8; i++) {
        if (mask & (1ull << i)) {
            sprintf(bn, "%d ", i);
            strcat(name, bn);
        }
    }
    return name;
}


uint64_t next_set_of_n_elements(uint64_t x) {
    uint64_t smallest, ripple, new_smallest, ones;

    if (x == 0)
        return 0;
    smallest = (x & -x);
    ripple = x + smallest;
    new_smallest = (ripple & -ripple);
    ones = ((new_smallest / smallest) >> 1) - 1;
    return ripple | ones;
}

// ----------------------------------------------
int pop(unsigned x) {
    x = x - ((x >> 1) & 0x55555555);
    x = (x & 0x33333333) + ((x >> 2) & 0x33333333);
    x = (x + (x >> 4)) & 0x0F0F0F0F;
    x = x + (x >> 8);
    x = x + (x >> 16);
    return x & 0x0000003F;
}

// ----------------------------------------------
int xor64(uint64_t addr) {
    return (pop(addr & 0xffffffff) + pop((addr >> 32) & 0xffffffff)) & 1;
}

int apply_bitmask(uint64_t addr, uint64_t mask) {
    return xor64(addr & mask);
}

std::vector<double> prob_function(std::vector <uint64_t> masks, int align_bit) {
    std::vector<double> prob;
    for (std::vector<uint64_t>::iterator it = masks.begin(); it != masks.end();
         it++) {
        uint64_t mask = *it;
        int count = 0;
        for (int set = 0; set < sets.size(); set++) {
            if (sets[set].size() == 0) continue;
            if (apply_bitmask(sets[set][0] >> align_bit, mask))
                count++;
        }
        //logDebug(" %.2f\n", (double) count / sets.size());
        prob.push_back((double) count / sets.size());
    }
    return prob;
}
std::vector <uint64_t> find_function(int bits, int uint64_t_bit, int align_bit) {
    // try to find a 2 bit function
    uint64_t start_mask = (1 << bits) - 1;
    std::set <uint64_t> func_pool;
    
    for (int set = 0; set < sets.size(); set++) {
        std::set <uint64_t> set_func;
        unsigned int mask = start_mask;

        //logDebug("Set %d...\n", set + 1);
        while (1) {
            if (sets[set].size() == 0) break;

            // check if mask produces same result for all addresses in set
            int ref = apply_bitmask(sets[set][0] >> align_bit, mask);
            int number_correct = (int)((float) sets[set].size() * (float) Percentage_ERR_HASH_Functions/100.0);
            int counter = 1;

            bool insert = true;
            for (int a = 0; a < sets[set].size(); a++) {
                
                if (apply_bitmask(sets[set][a] >> align_bit, mask) == ref) {
                    //insert = false;
                    //break;
                    counter++;
                }
            }
            
            if (counter >= number_correct ){//(insert) {
                set_func.insert(mask);
            }

            mask = next_set_of_n_elements(mask);
            if (mask <= start_mask
                || (mask & (1 << (uint64_t_bit - 1 - align_bit))) || countBits(mask) > bits) {
                break;
            }
        }
        // intersect with function pool
        if (func_pool.empty()) {
            func_pool.insert(set_func.begin(), set_func.end());
        }
        std::set_intersection(set_func.begin(), set_func.end(),
                              func_pool.begin(), func_pool.end(),
                              std::inserter(func_pool, func_pool.begin()));
    }
    std::vector <uint64_t> func;
    for (std::set<uint64_t>::iterator f = func_pool.begin();
         f != func_pool.end(); f++) {
        func.push_back((*f) << ADDRESS_ALIGNMENT);
    }
    return func;
}
