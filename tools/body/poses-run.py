import json,sys
from pose import *
Q=[('squat','sq_back',.93,dict(sex='male',grip=.17,hands=(-.035,.028),stance=.11,lat_knee=.035,elbow=(.35,-1,-.35),muscles=(('quads',1),('glutes',.9)))),
('dead','deadlift',.12,dict(sex='female',stance=.06,grip=.125,muscles=(('hams',1),('glutes',1),('low',.7)))),
('press','press',.92,dict(sex='female',stance=.07,grip=.135,muscles=(('shoulders',1),('triceps',.7)))),
('pushup','pushup',.35,dict(sex='male',stance=.05,grip=.15,muscles=(('chest',1),('triceps',.8)))),
('lunge','lunge',.95,dict(sex='female',stance=.05,muscles=(('quads',1),('glutes',.9)))),
('row','row',.95,dict(sex='male',stance=.075,grip=.15,muscles=(('back',1),)))]
Q+=[('standm','deadlift',1,dict(sex='male',stance=.06,grip=.15)),('standf','deadlift',1,dict(sex='female',stance=.05,grip=.135)),
('muscm','deadlift',1,dict(sex='male',stance=.075,grip=.19,muscles=(('back',.9),('glutes',.55),('hams',.35),('shoulders',.7),('triceps',.25)))),
('lie','lie',0,dict(sex='female',stance=.045,grip=.15,elbow=(1,0,.0))),('squat0','sq_back',.0,dict(sex='male',grip=.17,hands=(-.035,.028),stance=.11,elbow=(.35,-1,-.35)))]
w=sys.argv[1:]
for n,arcn,k,o in Q:
    if w and n not in w: continue
    json.dump(pose(arcn,k,**o),open(f'pose-{n}.json','w'));print(n)
