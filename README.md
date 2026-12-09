# Not So Refreshing paper's artifacts with modifications

## Building:
- Make sure you git clone https://github.com/robertmotr/unsuspicious_nvidia_gpu_tools one directory above this repository
    - Inside the makefile point the gpu tools path to the clone of the gpu tools above ^
    - Make sure the open-gpu-kernel-modules submodule in the GPU tools repo is pinned to a commit for your driver version
        - ABI may break, stuff may change, who knows what might happen. Also theres a comment about removing the `.offset` field that returns the physical address in the kernel driver or setting it to zero, so the ioctl trick might be patched in the future.
    - Run `make` inside the GPU tools repo to build the libraries that this artifact links against
- Just run `make` inside the artifact directory to build the artifacts against the gpu tools

## Running/reproducing our results:
Run these scripts which emit results into `results/`:

| Script | Folder | Takes |
|---|---|---|
| `run_rfm.sh` | `results/rfm` | under a minute |
| `run_rfm_hwcounters.sh` | `results/rfm_hwcounters` | under a minute |
| `run_stall_groups.sh` | `results/stall_groups` | about 20 minutes |
| `run_stall_groups_amap.sh` | `results/stall_groups_amap` | about 20 minutes |

- Note: you will need to adjust your conflict threshold inside `run_rfm.sh` and `run_rfm_hwcounters.sh`
    - You can empirically find it by looking for where theres a gap on blocks that have a longer access time, after running `run.sh` for the first time inside `results/rfm/fig4_access_times.png`