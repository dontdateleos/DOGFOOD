#!/bin/bash
export TAG=$1 ROT=$2 PITCH=$3 WHO=f OMP_NUM_THREADS=1
node turnl.js "[[\"$1-face\",[1,0,0,0,$3],\"f\",$2,2600,3000,1.02,0.56,\"n\",0,0.2356],[\"$1-prof\",[1,0,0,0,$3],\"f\",$2,1300,1500,1.02,0.56,\"n\",0,0.2356]]"
for c in white; do python3 -c "
import sys,woman,numpy as np
from PIL import Image
c=sys.argv[2]; d,l=dict(white=((15,11,13),(229,226,231)),black=((46,44,48),(236,235,238)))[c]; t=sys.argv[1]+'-'+c+'.png'
woman.bust('f',t,dark=d,light=l); a=np.asarray(Image.open(t)).astype('f4'); h=a.shape[0]
a[...,3]*=np.interp((np.arange(h)+.5)/h,(.36,.50,.64,.84),(1,.733,.333,0))[:,None]; Image.fromarray(np.clip(a,0,255).astype('u1')).save(t)" $1 $c; done
rm -f $1-face.png
