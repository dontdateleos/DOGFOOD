#!/bin/bash
# one.sh tag turn lift: one frame
export TAG=$1 ROT=$2 PITCH=$3 OMP_NUM_THREADS=1
LID=1,0,0,0,$3 node renl.js "[[\"$1-face\",\"m\",$2,3000,3000,1.02,0.56,0.19],[\"$1-prof\",\"m\",$2,1500,1500,1.02,0.56,0.19]]"
python3 fr.py $1; rm -f $1-face.png
