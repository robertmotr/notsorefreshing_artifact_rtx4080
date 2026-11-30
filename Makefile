# Compiler and flags
NVCC = nvcc
NVCCFLAGS = -w -std=c++14 -g -arch=sm_89 -Xptxas -dlcm=cg -O0  # Device compiler flags
CXXFLAGS = -w -std=c++11  # Host compiler flags (passed through -Xcompiler)

# Source files
SRCS = gddr_reverseengineering.cu \
       RFM_Covertchannel_receiver_with_physidech.cu \
       RFM_Covertchannel_sender_with_physidech.cu \
	   LastPagesEvaluaiton.cu \
	   RFM_leakage.cu \
	   slow_down.cu \
	   bankprofiler.cu

# Executables (one for each source file)
TARGETS = gddr_reverseengineering \
          RFM_Covertchannel_receiver_with_physidech \
          RFM_Covertchannel_sender_with_physidech \
		  LastPagesEvaluaiton \
		  RFM_leakage \
		  slow_down \
		  bankprofiler 

# Default rule
all: $(TARGETS)

# Compile each source file into its executable
$(TARGETS): %: %.cu
	$(NVCC) $(NVCCFLAGS) $< -o $@

# Clean up build artifacts
clean:
	rm -f $(TARGETS)

# Phony targets
.PHONY: all clean
