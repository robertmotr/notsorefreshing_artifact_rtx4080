import csv
import numpy as np
import matplotlib.pyplot as plt
import os
import re
import time
import sys
folder_path = './Blender_data/'
outputFolder_name = sys.argv[1]

pattern = re.compile(r"(.+)\.csv") #(r"https___([a-zA-Z]+)_com_(\d+)\.csv")
merged_name = "s"
# Iterate through all the files in the folder
for filename in os.listdir(folder_path):
    file_path = os.path.join(folder_path, filename)
    if os.path.isfile(file_path):
        match = pattern.match(filename)
        print(f"Processing file: {filename}")
        if match:
            website = match.group(1)  # Extract the website name
            #number = match.group(2)   # Extract the number
            merged_name = website# + number
        # Add your file processing code here
        full_path = os.path.join(folder_path, filename)
        with open(full_path, 'r') as file:
            csv_reader = csv.reader(file)
            data = []
            for row in csv_reader:
                data.append([int(val) for val in row])

            data = np.array(data)
            rows_to_delete = np.any(data > 2500, axis=1)
            data = data[~rows_to_delete]
            data = np.transpose(data)
            #data = data[:,400000:500000]
            print(np.max(data))

            data = (data) / (np.max(data))

            # Define colors based on data values
            #colors = plt.cm.viridis(data)  # Using the Viridis colormap
            colors = plt.cm.Greys(data)  # Normalize the data between 0 and 1 for colormap

            # Plot the memorygram
            plt.figure(figsize=(20, 10))
            plt.imshow(colors, aspect='auto', interpolation='nearest',vmin=np.min(data), vmax=np.max(data))  # Set vmin and vmax to the data range
            plt.tick_params(axis='x', which='both', bottom=False, top=False, labelbottom=False)
            plt.tick_params(axis='y', which='both', left=False, right=False, labelleft=False)
            #plt.colorbar(label='Value')
            #plt.title('Memorygram')
            #plt.xlabel('Columns')
            #plt.ylabel('Rows')




            # Iterate through all the files in the folder
            match = pattern.match(filename)
            if match:
                website = match.group(1)  # Extract the website name
                #number = match.group(2)   # Extract the number
                merged_name = website# + number
                print(f"Processing file: {file_path}, Merged name: {merged_name}")

            output_dir = outputFolder_name#'./Memorygrams/'
            output_path = os.path.join(output_dir, f"{merged_name}.png")
            plt.savefig(output_path)
            time.sleep(4)
            plt.close()