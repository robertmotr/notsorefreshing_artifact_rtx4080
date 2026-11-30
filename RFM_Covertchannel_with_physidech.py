import os
import shutil
import time
import psutil
import signal
import numpy as np
from multiprocessing import Process
import subprocess as subprocess
import psutil



def run_proc(cmd_name, CPU):
    p = psutil.Process()
    p.cpu_affinity([CPU])

    os.system(cmd_name)
    #print('Run child process %s (%s)...' % (cmd_name, os.getpid()))

argument1 = "./RFM_Covertchannel_receiver_with_physidech"
#print(datafilename)
receiver = Process(target=run_proc, args=(argument1,0))

argument2 = "./RFM_Covertchannel_sender_with_physidech"
sender = Process(target=run_proc, args=(argument2,1))


receiver.start()
time.sleep(1.25)
sender.start()
#receiver.join()

#sender.join()
