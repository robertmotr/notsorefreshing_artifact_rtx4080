import math
Threshold = 2000



def covertMessagePasre():
    covertmessage=""
    receiverValues = []
    Numberof1s = 0
    Numberof0s = 0
    with open("threshold.txt") as f:
        line = 1
        while line:
            line =f.readline()
            if line != '\n' and line:
                x=int(line)#[(index1+2):-1])
                receiverValues.append(x)
    #print("data samples size: ", len(receiverValues))
    i=0
    numberofCons0=0
    numberofCons1=0
    previous = 0
    while i<len(receiverValues):
        if(receiverValues[i]>Threshold):
            numberofCons1 = numberofCons1+1
            while numberofCons0>2:
                covertmessage = covertmessage + '0'
                Numberof0s = Numberof0s + 1
                numberofCons0 = numberofCons0-3
            
            numberofCons0=0
        else:
            numberofCons0 = numberofCons0+1
            while numberofCons1>0:
                #if numberofCons1 <= 2 and numberofCons1>0:
                covertmessage = covertmessage + '1'
                numberofCons1 = numberofCons1 - 1
                Numberof1s= Numberof1s + 1
            numberofCons1=0
        i = i+1
    while numberofCons0>2:
        covertmessage = covertmessage + '0'
        Numberof0s = Numberof0s - 4
        numberofCons0 = 0 #numberofCons0-4
    while numberofCons1>0:
        #if numberofCons1 <= 2 and numberofCons1>0:
        covertmessage = covertmessage + '1'
        Numberof1s = Numberof1s -2
        numberofCons1= 0
    print("Detected:")
    print("Number of 1s: ", Numberof1s)
    print("Number of 0s: ", Numberof0s)
    return covertmessage





def levenshtein_distance(s1, s2):
    if len(s1) < len(s2):
        return levenshtein_distance(s2, s1)

    # If one of the strings is empty
    if len(s2) == 0:
        return len(s1)

    # Initialize the distance matrix
    previous_row = range(len(s2) + 1)
    
    for i, c1 in enumerate(s1):
        current_row = [i + 1]
        for j, c2 in enumerate(s2):
            insertions = previous_row[j + 1] + 1
            deletions = current_row[j] + 1
            substitutions = previous_row[j] + (c1 != c2)
            current_row.append(min(insertions, deletions, substitutions))
        previous_row = current_row
    
    return previous_row[-1]

# Example usage
ground_truth=""
covert_message=ground_truth

with open('randomcovertmes.txt', 'r') as file:
    # Read the entire content of the file into a variable
    ground_truth = file.read()

# Print the contents of the file (optional)
#print(ground_truth)

with open('threshold.txt', 'r') as file:
    # Read the entire content of the file into a variablecovertmessage.txt
    covert_message = file.read()



covert_message = covertMessagePasre()
with open("decdedMessage.txt", "w") as file:
    file.writelines(covert_message)
#print(covert_message)
numErrors = levenshtein_distance(ground_truth, covert_message)
print(f"Levenshtein distance between ground_truth and covert_message is {numErrors}")

error_rate = (100.0* numErrors)/(1.0 * len(ground_truth))
print(f"Error rate is {error_rate}%")