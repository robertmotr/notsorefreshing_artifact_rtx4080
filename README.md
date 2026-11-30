# GDDR_Attacks
Reverse engineering: run ./gddr_reverseengineering code. For Geforce 3070, change the Threshold value.

   -Requirements: use the Driver_Change folder to update the driver in order to get the physical address
                  driver_install.sh is the file that installs driver. You need to create a configuration file in /etc/modprobe.d/ with the following test in it: options nvidia NVreg_OpenRmEnableUnsupportedGpus=1. Please check this link: https://us.download.nvidia.com/XFree86/Linux-x86_64/515.43.04/README/kernel_open.html. purge_nvidia.sh is the file that removes the nvidia driver from the machine.

The following attacks requires NVIDIA MPS to run: use the nvidia-cuda-mps-control -d command to run it. To stop already running MPS, use echo quit | nvidia-cuda-mps-control.

Covert channel: run RFM_Covertchannel_with_physidech.py code to send the random message, and then run covertchannelevaluation.py to measure error rate. This covert channel works on GeForce RTX 4060.

Slow-down attack: run ./slow_down code to start slower code. Then run the other benchmark. In our code, we used blender benchmark in phoronix-test-suite. You can look at it at https://openbenchmarking.org/tests. Download phoronix-test-suite from https://github.com/phoronix-test-suite/phoronix-test-suite, then run ./phoronix-test-suite benchmark blender. 

Covert channel and slow-down attacks are on GeForce RTX 4060. We need modifications to adjust it to other GeForce GPUs.

Side channel attacks:
 
 Proof-of-concept on GeForce RTX 4060: (with MPS)

 Blender 3D object fingerprinting: run sidechannelautomatic.py code. It automatically runs memory bank profiler code and starts rendering blender objects, after collecting samples for each of the blender, it runs memorygram.py code to produce memorygrams and then deletes the CSV files. The reason to delete CSV files is that they take up huge storage. 
 For this attack, the requirements are 1) you need to install blender on your system and 2) start MPS before you run this attack (nvidia-cuda-mps-control -d) 

Proof-of-concept on Jetson Oring AGX 64GB: (without MPS, jetson doesn't support MPS)

   You need to go to the AtacksOnJetson folder. 3 Attacks are in different folders. For Spec benchmark fingerprinting, you need to run ./specfingerprint.sh

   For Web and Video Fingerprinting attacks, you need to run ./timeseriesdatacollection_web and ./timeseriesdatacollection_video codes, respectively.

   The codes will collect the data in CSV files.


NOTE: Although it requires root access to start MPS, on default, non-root users can start MPS without root privilege.