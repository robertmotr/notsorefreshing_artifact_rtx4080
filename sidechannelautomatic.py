import subprocess
import sys
import os

script_dir = os.path.dirname(os.path.abspath(__file__))
sidechannel_path = os.path.join(script_dir, 'sidechannel.sh')

blenders = [1,3,4,7,8,9,10,13,14,16,17,18,19,20,21,23,24,25,27,28,29,30,31,32,33,34,35,36,37,39,40,41,42,43,44,45,46,48,49,50]
def sidechannel(blendID,start,end):
    # Call the shell script with the input_value
    try:
        result = subprocess.run([sidechannel_path, str(blendID),str(start),str(end)], check=True, text=True, capture_output=True)
        print(result.stdout)
    except subprocess.CalledProcessError as e:
        print(f"Error occurred: {e}", file=sys.stderr)
        print(e.stdout, file=sys.stderr)
        print(e.stderr, file=sys.stderr)
        sys.exit(1)


def memorygram(folderName):
    # Call the other Python script with the input_value
    try:
        result = subprocess.run(['python3', 'memorygram.py',folderName], check=True, text=True, capture_output=True)
    except subprocess.CalledProcessError as e:
        print(f"Error occurred: {e}")
        print(e.stdout)
        print(e.stderr)
        sys.exit(1)

def create_folder_inside_existing(existing_folder, new_folder_name):
    # Construct the path for the new folder
    new_folder_path = os.path.join(existing_folder, new_folder_name)
    
    try:
        # Create the new folder
        os.makedirs(new_folder_path, exist_ok=True)
        print(f"Folder '{new_folder_path}' created successfully.")
    except Exception as e:
        print(f"Error occurred: {e}")



def delete_all_files_in_folder(folder_path):
    try:
        for filename in os.listdir(folder_path):
            file_path = os.path.join(folder_path, filename)
            if os.path.isfile(file_path):
                os.unlink(file_path)
                print(f"Deleted file: {file_path}")
            elif os.path.isdir(file_path):
                print(f"Skipping directory: {file_path}")
    except Exception as e:
        print(f"Error occurred: {e}")

if __name__ == "__main__":
    for i in blenders:
        sidechannel(blendID=i,start=1,end=2)
        existingFolder = './Blender_data/'
        newFolderName = 'blend' + str(i)
        create_folder_inside_existing(existingFolder,newFolderName)
        MemorygramOutputFolderPath = os.path.join(existingFolder, newFolderName)
        memorygram(MemorygramOutputFolderPath)
        deleteFilesFolderPath = './Blender_data'
        delete_all_files_in_folder(deleteFilesFolderPath)