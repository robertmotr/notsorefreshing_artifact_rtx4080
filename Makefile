NVCC ?= /usr/local/cuda/bin/nvcc

# RFM_leakage and stall_groups_amap use these tools (hwcounters, amap, rmspy).
# They have to be built first: `make` in that folder.
GPU_TOOLS ?= ../unsuspicious_nvidia_gpu_tools

# The artifact's own flags. -dlcm=cg turns the L1 cache off (paper, section 3.2). -I. finds definitions.h.
NVCCFLAGS = -w -std=c++14 -g -arch=sm_89 -Xptxas -dlcm=cg -O0 -I.

HAMMER_ITERATIONS ?= 5000

all: LastPagesEvaluaiton RFM_leakage stall_groups stall_groups_amap

LastPagesEvaluaiton: LastPagesEvaluaiton.cu ./definitions.h
	$(NVCC) $(NVCCFLAGS) $< -o $@

RFM_leakage: RFM_leakage.cu $(GPU_TOOLS)/build/libhwcounters.a $(GPU_TOOLS)/build/libamap.a
	$(NVCC) $(NVCCFLAGS) -DHammerIterations=$(HAMMER_ITERATIONS) \
	    -I$(GPU_TOOLS)/hwcounters -I$(GPU_TOOLS)/amap -I$(GPU_TOOLS)/rmspy \
	    $< -o $@ $(GPU_TOOLS)/build/libhwcounters.a $(GPU_TOOLS)/build/libamap.a

# The scan that sorts the blocks of the last page into groups that stall each other (run_stall_groups.sh).
stall_groups: stall_groups.cu
	$(NVCC) $(NVCCFLAGS) $< -o $@

# The same scan, which also writes where amap puts every block (run_stall_groups_amap.sh).
stall_groups_amap: stall_groups_amap.cu $(GPU_TOOLS)/build/libamap.a
	$(NVCC) $(NVCCFLAGS) -I$(GPU_TOOLS)/amap -I$(GPU_TOOLS)/rmspy $< -o $@ $(GPU_TOOLS)/build/libamap.a

clean:
	rm -f LastPagesEvaluaiton RFM_leakage stall_groups stall_groups_amap

.PHONY: all clean
