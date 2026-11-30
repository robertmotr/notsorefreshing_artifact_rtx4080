#!/bin/bash
BlendID=$1
Start=$2
End=$3


#for ((k=16; k<=64; k=k*2))
#do
for ((i=Start; i<=(End); i++))
do
    ./bankprofiler 1000000 > "./Blender_data/blend${BlendID}_${i}.csv" &       # openmp_backprop${k}_${i}.csv" & 
    sleep 4
    blender -b "./data/${BlendID}.blend" -o "//img/${BlendID}###" -F PNG -x 1 -f 1..1 -- --cycles-device CUDA --cycles-print-stats &
    sleep 60

    sleep 2
done