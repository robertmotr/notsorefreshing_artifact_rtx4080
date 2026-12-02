NVCC ?= /usr/local/cuda/bin/nvcc

# RFM_leakage can count hardware events with these tools (hwcounters, amap, rmspy; run_counters.sh).
# They have to be built first: `make` in that folder.
GPU_TOOLS ?= ../nv_gpu_tools

# The artifact's own flags. -dlcm=cg turns the L1 cache off (paper, section 3.2). -I. finds definitions.h.
NVCCFLAGS = -w -std=c++14 -g -arch=sm_89 -Xptxas -dlcm=cg -O0 -I.

HAMMER_ITERATIONS ?= 5000

all: LastPagesEvaluaiton RFM_leakage

LastPagesEvaluaiton: LastPagesEvaluaiton.cu ./definitions.h
	$(NVCC) $(NVCCFLAGS) $< -o $@

RFM_leakage: RFM_leakage.cu $(GPU_TOOLS)/build/libhwcounters.a $(GPU_TOOLS)/build/libamap.a
	$(NVCC) $(NVCCFLAGS) -DHammerIterations=$(HAMMER_ITERATIONS) \
	    -I$(GPU_TOOLS)/hwcounters -I$(GPU_TOOLS)/amap -I$(GPU_TOOLS)/rmspy \
	    $< -o $@ $(GPU_TOOLS)/build/libhwcounters.a $(GPU_TOOLS)/build/libamap.a

clean:
	rm -f LastPagesEvaluaiton RFM_leakage

.PHONY: all clean
