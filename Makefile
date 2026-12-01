NVCC ?= /usr/local/cuda/bin/nvcc

# The artifact's own flags. -dlcm=cg turns the L1 cache off (paper, section 3.2). -I. finds definitions.h.
NVCCFLAGS = -w -std=c++14 -g -arch=sm_89 -Xptxas -dlcm=cg -O0 -I.

HAMMER_ITERATIONS ?= 5000

all: LastPagesEvaluaiton RFM_leakage

LastPagesEvaluaiton: LastPagesEvaluaiton.cu ./definitions.h
	$(NVCC) $(NVCCFLAGS) $< -o $@

RFM_leakage: RFM_leakage.cu
	$(NVCC) $(NVCCFLAGS) -DHammerIterations=$(HAMMER_ITERATIONS) $< -o $@

clean:
	rm -f LastPagesEvaluaiton RFM_leakage

.PHONY: all clean
