import os,sys,numpy as np,soundfile as sf
from calm import *
import calm
def tune(s,ch,b,txt,beats=4,**k):
    for i,w in enumerate(txt.split("|")):
        t=sum(float(x.split(":")[1]) for x in w.split()); assert abs(t-beats)<1e-6,(ch,b,i,w,t)
    return s.line(ch,b,txt,bar=beats,**k)
def dew():
    # 19 Dew on the Loam. F major, solo piano, a new morning; a warm pad comes up under it
    s=Song(66,19,.014); b=0
    def left(b,bs,mid_,v=.3,k=0):  # bass, then two or three notes that wander in; never quite the same bar twice
        s.piano(b,bs[0],v*1.05,4.4)
        pos=[(1,2.5),(1.5,2.5),(1,2,3.5),(1.5,3)][k%4]; n=[bs[1]]+list(mid_)
        for j,q in enumerate(pos): s.piano(b+q,n[j%len(n)],v*.8,4.2-q)
    s.chord(0,["F2","C3","A3","E4","G4"],.36,7.5,.09); s.chord(8,["Bb1","F2","A3","D4","F4"],.34,7.5,.09); s.piano(5,"C5",.3,3); s.piano(13,"C5",.28,1.5); s.piano(14,"A4",.26,2)
    A=[(["F2","C3"],["A3","G4"]),(["A1","E3"],["C4","G4"]),(["Bb1","F3"],["A3","D4"]),(["C2","G3"],["D4","E4"]),(["D2","A2"],["C4","F4"]),(["Bb1","F2"],["C4","D4"]),(["G1","D3"],["Bb3","F4"]),(["C2","G2"],["Bb3","F4"])]
    t1="r:1 C5:1 F5:1 E5:1 | C5:4 | r:1 D5:1 F5:1 A5:1 | G5:4 | r:1 F5:1 E5:1 C5:1 | D5:2 C5:2 | r:1 A4:1 Bb4:1 D5:1 | C5:4"
    t2="r:1 C5:1 F5:1 E5:1 | G5:2 C5:2 | r:1 D5:1 F5:1 A5:1 | C6:2 G5:2 | r:1 A5:1 F5:1 E5:1 | F5:2 D5:2 | r:.5 D5:1 C5:1 Bb4:1.5 | A4:4"
    b=16; tune(s,"piano",b,t1,v=.45)
    for i,(l,m) in enumerate(A): left(b+i*4,l,m,.3,i)
    b=48; tune(s,"piano",b,t2,v=.5)
    A2=A[:7]+[(["F2","C3"],["G3","E4"])]
    for i,(l,m) in enumerate(A2): left(b+i*4,l,m,.33,i+1); s.pad(b+i*4,[l[1],m[0],m[1]],4,.2+.02*i,bright=.35)
    # the light goes behind a cloud: Db and Eb, borrowed from the minor side
    b=80; B=[("Db2","Ab2",["F3","C4","Eb4"]),("Eb2","Bb2",["G3","C4","F4"]),("F2","C3",["Ab3","C4","Eb4"]),("F2","C3",["Ab3","Eb4","G4"]),("Db2","Ab2",["F3","C4","Eb4"]),("Eb2","Bb2",["G3","C4","F4"]),("C2","G2",["Bb3","D4","F4"]),("C2","G2",["Bb3","D4","E4"])]
    tune(s,"piano",b,"F5:3 Ab5:1 | G5:4 | C6:2 Ab5:2 | G5:2 Eb5:2 | F5:3 Ab5:1 | Bb5:2 G5:2 | G5:1.5 F5:.5 D5:2 | C5:4",v=.53)
    for i,(x,y,z) in enumerate(B): s.chord(b+i*4,[x,y]+z,.36,4.2,.05); s.piano(b+i*4+2.5,z[i%3],.24,1.6); s.pad(b+i*4,[y]+z,4,.36,bright=.5); s.sub(b+i*4,x,3.9,.4)
    # home again, the tune an octave up, thin as glass
    b=112; tune(s,"piano",b,"r:1 C6:1 F6:1 E6:1 | C6:4 | r:1 D6:1 F6:1 A6:1 | G6:4 | r:1 A5:1 F5:1 E5:1 | F5:2 D5:2 | r:.5 D5:1 C5:1 Bb4:1.5 | A4:4",v=.4)
    for i,(l,m) in enumerate(A2): left(b+i*4,l,m,.29,i+2); s.pad(b+i*4,[l[1],m[0]],4,.26-.015*i,bright=.3)
    b=144; s.marks=[(b,8,.3)]; s.chord(b,["Bb1","F2","A3","D4","F4"],.3,4,.08); s.piano(b+2,"C5",.28,3); s.chord(b+4,["F1","F2","C3","G3","A3","E4"],.28,12,.12); s.piano(b+7,"C5",.24,9); s.pad(b,["F3","A3","C4"],8,.16,bright=.2)
    return s,dict(piano=0,pad=-9,sub=-15),dict(wet=.42,room=3.6)
def still():
    # 20 Stillwater. Eb with a raised fourth, no beat at all: pads like slow water, glass drops with echoes
    s=Song(52,20,.02); C=[["Eb2","Bb2","G3","D4","F4"],["Eb2","C3","G3","A3","F4"],["C2","G2","Eb3","Bb3","D4"],["Ab1","Eb3","G3","C4","D4"],["Eb2","Bb2","G3","D4","F4"],["Eb2","C3","G3","A3","F4"],["F2","C3","Ab3","Eb4","G4"],["Bb1","F3","Ab3","C4","Eb4"],
      ["Gb2","Db3","F3","Bb3","Ab4"],["Ab1","Eb3","Gb3","C4","F4"],["C2","G2","Eb3","Bb3","D4"],["Ab1","Eb3","G3","C4","D4"],["Eb2","Bb2","F3","G3","D4"],["Eb2","Bb2","F3","G3","Bb3"]]
    D={0:[(3,"Bb5"),(4,"G5"),(5.5,"D6")],1:[(2.5,"A5"),(3.5,"C6"),(5,"G5")],2:[(2,"G5"),(3,"Bb5"),(4.5,"F6"),(6,"D6")],3:[(3,"C6"),(4.5,"G5")],4:[(1.5,"Bb5"),(2.5,"G5"),(4,"D6"),(5.5,"F6")],5:[(2.5,"A5"),(3.5,"C6"),(5,"F6"),(6.5,"C6")],6:[(1.5,"Eb6"),(3,"C6"),(4.5,"G5")],7:[(2,"F5"),(3.5,"C6"),(5,"Eb6")],8:[(2,"Bb5"),(3,"Db6"),(4.5,"F6")],9:[(2,"Eb6"),(3.5,"C6"),(5,"F5")],10:[(2,"G5"),(3,"Bb5"),(4.5,"F6"),(6,"D6")],11:[(3,"C6"),(4.5,"G5")],12:[(3,"Bb5"),(4,"G5"),(5.5,"D6")],13:[(3,"F5"),(4.5,"Bb5")]}
    for i,c in enumerate(C):
        b=i*8; v=.3+.12*np.sin(np.pi*i/13); s.pad(b,c[1:],8,v,a=3.4,r=4.5,bright=.3+.3*np.sin(np.pi*i/13)); s.sub(b,c[0] if mid(c[0])>=34 else mid(c[0])+0,7.6,.35)
        for q,p in D[i]: s.glass(b+q,p,.34+.1*np.sin(np.pi*i/13),5)
        if i in(1,3,5,7,9,11): s.piano(b,c[0],.26,8); s.piano(b+1,mid(c[1]),.22,7)
    # one cello, far off, sings across the middle
    for b,p,d in((34,"G3",3),(37,"Bb3",3),(40,"A3",5),(45,"G3",3),(48,"Ab3",4),(52,"C4",4),(56,"Bb3",7.5),(64,"Bb3",3),(67,"Db4",5),(72,"C4",7),(80,"Bb3",4),(84,"G3",3.8),(88,"G3",7)): s.real("cellos",b,p,d,.33)
    s.marks=[(100,12,.25)]
    return s,dict(pad=0,glass=-2,sub=-12,piano=-7,cellos=-7),dict(wet=.75,room=5.5,dark=3000,echoes=dict(glass=(60/52*.75,.45,5)),wobble=3.2,fade=6)
def stone():
    # 21 Old Stone. C dorian, under the ground: low piano, a pluck that answers itself, one light far above
    s=Song(58,21,.015); 
    H=[("C2","G2",["Eb3","Bb3"]),("C2","G2",["Eb3","A3"]),("Ab1","Eb2",["C3","G3"]),("F2","C3",["Ab3","Eb4"]),("C2","G2",["Eb3","Bb3"]),("Bb1","F2",["D3","A3"]),("Ab1","Eb2",["C3","G3"]),("G1","D3",["F3","C4"])]
    t1="C4:1.5 Eb4:.5 D4:2 | r:1 G4:1 A4:2 | G4:1.5 Eb4:.5 C4:2 | r:2 C4:1 D4:1 | Eb4:1.5 G4:.5 F4:2 | r:1 D4:1 F4:2 | Eb4:2 C4:2 | D4:4"
    t2="C5:1.5 Eb5:.5 D5:2 | r:1 G5:1 A5:2 | G5:1.5 Eb5:.5 C5:2 | r:2 C5:1 D5:1 | Eb5:1.5 G5:.5 Bb5:2 | r:1 A5:1 F5:2 | G5:2 Eb5:2 | D5:4"
    pl=[["G4","C5"],["A4","Eb5"],["C5","G4"],["Ab4","C5"],["Bb4","Eb5"],["F4","A4"],["G4","Eb5"],["C5","F4"]]
    s.pad(0,["C2","G2","C3"],16,.3,a=5,bright=.15); s.piano(2,"C2",.3,7); s.piano(9,"G2",.26,6); 
    for q,p in((5,"G4"),(6,"C5"),(11,"A4"),(12,"Eb5"),(14,"D5")): s.pluck(q,p,.36,1.4,.4)
    b=16; tune(s,"piano",b,t1,v=.42)
    for i,(x,y,z) in enumerate(H): s.piano(b+i*4,x,.34,4.2); s.piano(b+i*4+2,y,.24,2.2); s.pad(b+i*4,[y]+z,4,.24,bright=.2,a=1.8); s.pluck(b+i*4+3,pl[i][0],.3); s.pluck(b+i*4+3.5,pl[i][1],.26)
    # the hall opens: the tune rises, cellos under it
    b=48; tune(s,"piano",b,t2,v=.47)
    for i,(x,y,z) in enumerate(H):
        s.piano(b+i*4,x,.36,4.2); s.chord(b+i*4+1,[y]+z,.24,3.1,.05); s.pad(b+i*4,[y]+z,4,.34,bright=.35,a=1.6); s.sub(b+i*4,x,3.9,.4); s.real("cellos",b+i*4,mid(y)+(12 if mid(y)<43 else 0),4.1,.32); s.pluck(b+i*4+2.5,pl[i][0],.32); s.pluck(b+i*4+3,pl[i][1],.28); s.pluck(b+i*4+3.75,mid(pl[i][0])+12,.18)
    # one light: Ab, Bb, Eb, then back into the dark
    b=80; G=[("Ab1","Eb3",["G3","C4"]),("Bb1","F3",["A3","D4"]),("Eb2","Bb2",["G3","D4"]),("C2","G2",["Eb3","Bb3"]),("Ab1","Eb3",["G3","C4"]),("Bb1","F3",["G3","D4"]),("C2","G2",["F3","Eb4"]),("C2","G2",["E3","D4"])]
    tune(s,"glass",b,"r:1 C6:1 G5:2 | r:1 D6:1 F5:2 | r:1 Bb5:1 G5:2 | r:4 | r:1 Eb6:1 C6:2 | r:1 D6:1 Bb5:2 | r:1 G5:1 C6:2 | r:4",v=.4)
    for i,(x,y,z) in enumerate(G): s.piano(b+i*4,x,.33,4.4); s.pad(b+i*4,[y]+z,4,.4-.02*i,bright=.45,a=1.8); s.sub(b+i*4,x,3.9,.35); s.real("cellos",b+i*4,mid(z[0]),4.1,.3) if i<7 else None
    b=112; tune(s,"piano",b,"C4:1.5 Eb4:.5 D4:2 | r:1 G4:1 A4:2 | G4:1.5 Eb4:.5 C4:2 | G3:4",v=.36)
    for i,(x,y,z) in enumerate(H[:3]+[("C2","G2",["D3","G3"])]): s.piano(b+i*4,x,.3,4.2 if i<3 else 10); s.piano(b+i*4+2,y,.2,2.2 if i<3 else 8); s.pad(b+i*4,[y]+z,4,.24-.03*i,bright=.15,a=1.6); s.pluck(b+i*4+3,pl[i][0],.25-.03*i)
    s.marks=[(b+8,8,.35)]
    return s,dict(piano=0,pad=-5,pluck=-7,glass=-3,sub=-13,cellos=-9),dict(wet=.72,room=5.2,dark=2700,echoes=dict(pluck=(60/58*.75,.5,6),glass=(60/58*.75,.4,4)),fade=4)
def field():
    # 22 The Long Field. Bb major, a slow waltz for walking: piano, clarinet, cello, a little harp
    s=Song(92,22,.013); b=0
    C={"Bb":["Bb1","F3","Bb3","D4"],"Dm":["D2","A2","F3","C4"],"Eb":["Eb2","Bb2","G3","D4"],"Bb/D":["D2","Bb2","F3","Bb3"],"Cm":["C2","G2","Eb3","Bb3"],"Gm":["G1","D3","Bb3","F4"],"F":["F2","C3","A3","C4"],"Fs":["F2","C3","Bb3","C4"],"Gb":["Gb2","Db3","F3","Bb3"],"Ab":["Ab1","Eb3","G3","C4"],"Ebm":["Eb2","Bb2","Gb3","Db4"]}
    def waltz(b,c,v,k):
        q=C[c]; s.piano(b,q[0],v*1.1,3.1)
        if k%4==3: s.piano(b+1,q[1],v*.7,2.1); s.piano(b+2,q[2],v*.68,1.1)
        else: s.chord(b+1,q[1:],v*.68,1.9,.02); s.piano(b+2,q[2],v*.5,1) if k%2 else None
    for i,c in enumerate(["Bb","Eb","Bb","Fs"]): waltz(i*3,c,.34,i)
    P=["Bb","Dm","Eb","Bb/D","Cm","Gm","Eb","F"]; t="D5:2 C5:1 | F4:3 | G4:1 Bb4:1 C5:1 | D5:3 | Eb5:2 D5:1 | Bb4:2 F4:1 | G4:1.5 Bb4:.5 D5:1 | C5:3"
    P2=["Bb","Dm","Eb","Bb/D","Cm","F","Bb","Bb"]; tb="D5:2 C5:1 | F4:3 | G4:1 Bb4:1 C5:1 | F5:3 | Eb5:1 D5:1 G4:1 | C5:2 A4:1 | Bb4:3 | r:3"
    b=12; tune(s,"piano",b,t,3,v=.46); tune(s,"piano",b+24,tb,3,v=.46)
    for i,c in enumerate(P+P2): waltz(b+i*3,c,.35,i)
    s.line("clarinet",b+42,"r:1 D4:1 F4:1 | C5:2 Bb4:1",v=.35)
    b=60; tune(s,"clarinet",b,t.replace("F4:3 ","F4:2 A4:1 "),3,v=.42); tune(s,"clarinet",b+24,tb.replace("r:3","r:3"),3,v=.44)
    ce="F3:3 | A3:3 | G3:3 | F3:3 | G3:3 | Bb3:3 | Bb3:2 G3:1 | A3:3 | F3:3 | A3:2 C4:1 | Bb3:3 | Bb3:3 | G3:3 | F3:3 | F3:3 | D3:3"; tune(s,"cellos",b,ce,3,v=.36)
    for i,c in enumerate(P+P2):
        waltz(b+i*3,c,.35,i); s.pad(b+i*3,C[c][1:],3,.22,a=1.2,r=2,bright=.3)
        if i%2: q=C[c]; [s.real("harp",b+i*3+j*.5,mid(q[1+j%3])+12*(1+j//3),3.1-j*.5,.34) for j in range(4)]
    # over the hill: the colours change
    b=108; R=["Gb","Ab","Bb","Bb/D","Ebm","Ab","Fs","F"]; u="Bb4:1 Db5:1 F5:1 | Eb5:3 | D5:1 F5:1 Bb5:1 | F5:3 | Gb5:2 F5:1 | Eb5:2 C5:1 | F5:1.5 Eb5:.5 Bb4:1 | C5:3"
    tune(s,"piano",b,u,3,v=.56); tune(s,"violins",b,u,3,v=.4); tune(s,"cellos",b,"Db4:3 | C4:3 | Bb3:3 | D4:3 | Db4:3 | C4:3 | Bb3:3 | A3:3",3,v=.42)
    for i,c in enumerate(R): waltz(b+i*3,c,.42,i); s.pad(b+i*3,C[c][1:],3,.36,a=1,r=2,bright=.5); s.sub(b+i*3,C[c][0],2.9,.4); q=C[c]; [s.real("harp",b+i*3+j*.5,mid(q[1+j%3])+12*(1+j//3),3.1-j*.5,.38) for j in range(6 if i%2 else 3)]
    b=132; tune(s,"piano",b,t,3,v=.52); tune(s,"clarinet",b,"Bb4:3 | C5:3 | Bb4:3 | F4:3 | G4:3 | D4:3 | G4:3 | A4:3",3,v=.34); tune(s,"cellos",b,"|".join(ce.split("|")[:8]),3,v=.36)
    for i,c in enumerate(P): waltz(b+i*3,c,.38,i); s.pad(b+i*3,C[c][1:],3,.28,a=1.2,r=2,bright=.35)
    b=156; tune(s,"piano",b,tb,3,v=.42); s.marks=[(b+12,9,.4)]
    for i,c in enumerate(P2): waltz(b+i*3,c,.31-.01*i,i) if i<6 else None
    s.chord(b+18,["Bb1","F3","C4","D4"],.27,9,.1); s.piano(b+21,"F5",.24,6); s.piano(b+22.5,"C6",.2,5); s.real("clarinet",b+18,"D4",5,.25)
    return s,dict(piano=0,clarinet=-1,cellos=-8,violins=-9,harp=-11,pad=-11,sub=-15),dict(wet=.42,room=3.,wobble=1.3)
def rain():
    # 23 Rain on the Roof. E major, 76: a soft electric piano ticks along like drops, the piano says little
    s=Song(76,23,.011); C={"E":["E2","B3","E4","F#4","G#4","B4"],"C#m":["C#2","G#3","E4","F#4","G#4","B4"],"A":["A1","A3","C#4","E4","G#4","B4"],"B":["B1","B3","C#4","E4","F#4","B4"],"F#m":["F#2","A3","C#4","E4","G#4","C#5"],"G#m":["G#1","G#3","B3","D#4","F#4","B4"],"Am":["A1","A3","C4","E4","G4","B4"]}
    pats=[[5,2,None,4,3,None,1,4],[4,None,2,5,None,3,1,None],[5,3,None,4,1,None,2,3],[4,2,None,5,None,3,None,1]]
    def drops(b,c,v,k):
        for j,i in enumerate(pats[k%4]):
            if i is not None and not(v<.3 and j==7): s.ep(b+j*.5,C[c][i],v*(1.15 if j in(0,3) else .85))
    I_=["E","C#m","A","B"]
    for i,c in enumerate(I_+I_): drops(i*4,c,.26+.012*i,i); (s.pad(i*4,C[c][1:4],4,.2,bright=.25),s.sub(i*4,mid(C[c][0]),3.8,.3)) if i>3 else None
    t="r:1.5 E5:.5 F#5:1 B4:1 | G#4:4 | r:1.5 E5:.5 G#5:1 F#5:1 | E5:2 B4:2 | r:1.5 E5:.5 F#5:1 B5:1 | G#5:3 F#5:1 | E5:1.5 C#5:.5 B4:2 | F#4:4"
    Q=["E","C#m","A","B","E","G#m","A","B"]; b=32; tune(s,"piano",b,t,v=.44)
    for i,c in enumerate(Q): drops(b+i*4,c,.33,i); s.pad(b+i*4,C[c][1:4],4,.24,bright=.3); s.sub(b+i*4,mid(C[c][0]),3.8,.38); s.piano(b+i*4,mid(C[c][0])+12*(mid(C[c][0])<33),.24,4)
    # shelter: the drops stop, warm chords
    b=64; W=["F#m","E","A","Am","F#m","G#m","A","B"]; u="C#5:1.5 E5:.5 G#5:2 | F#5:2 B4:2 | E5:1.5 G#5:.5 B5:2 | A5:1 G5:1 E5:2 | C#5:1.5 F#5:.5 B5:2 | G#5:2 D#5:2 | C#5:1 E5:1 F#5:1 G#5:1 | F#5:4"
    tune(s,"piano",b,u,v=.5)
    for i,c in enumerate(W): s.chord(b+i*4,[C[c][0]]+C[c][1:4],.34,4.1,.045); s.pad(b+i*4,C[c][1:5],4,.4,bright=.5); s.sub(b+i*4,mid(C[c][0]),3.8,.42); s.real("cellos",b+i*4,mid(C[c][1]),4.1,.32); (drops(b+i*4,c,.24,i) if i>=6 else None)
    b=96; tune(s,"piano",b,t.replace("F#4:4","E4:4"),v=.48); 
    Q2=Q[:7]+["E"]
    for i,c in enumerate(Q2): drops(b+i*4,c,.38,i+1); s.pad(b+i*4,C[c][1:4],4,.33,bright=.4); s.sub(b+i*4,mid(C[c][0]),3.8,.42); s.piano(b+i*4,mid(C[c][0])+12*(mid(C[c][0])<33),.27,4); s.glass(b+i*4+3,mid(C[c][5])+12,.22,3)
    b=128
    for i,c in enumerate(["C#m","A","E","E"]): drops(b+i*4,c,.27-.045*i,i); s.pad(b+i*4,C[c][1:4],4,.24-.04*i,bright=.25); s.sub(b+i*4,mid(C[c][0]),3.8,.3-.05*i)
    s.piano(b+8,"G#4",.3,6); s.piano(b+10,"B4",.26,6); s.piano(b+12,"E2",.24,9); s.piano(b+13,"F#5",.22,8); s.marks=[(b+8,8,.25)]
    return s,dict(ep=-5,piano=0,pad=-7,sub=-12,cellos=-11,glass=-12),dict(wet=.42,room=3.2,echoes=dict(ep=(60/76*.75,.28,3)),wobble=2.6)
def home():
    # 24 Home Before Dark. Ab major, the last light: slow piano chords, strings that take over the tune
    s=Song(60,24,.015); H=[["Ab1","Eb3","Bb3","C4"],["Db2","Ab2","F3","C4"],["F2","C3","Ab3","Eb4"],["Eb2","Bb2","Ab3","Bb3"],["Db2","Ab2","Eb3","F3"],["C2","G2","Eb3","Bb3"],["Bb1","F2","Db3","Ab3"],["Eb2","Bb2","Db3","Ab3"]]
    t="r:.5 Eb4:.5 Bb4:1 C5:2 | Ab4:1.5 G4:.5 F4:2 | r:.5 Ab4:.5 Eb5:1 C5:2 | Db5:1 C5:1 Bb4:2 | r:.5 Ab4:.5 Eb5:1 F5:2 | Eb5:1.5 Bb4:.5 G4:2 | r:.5 F4:.5 Ab4:1 Db5:2 | C5:1 Bb4:3"
    s.chord(0,["Ab1","Eb3","Bb3","C4","Eb4"],.33,4,.1); s.chord(4,["Db2","Ab2","F3","C4","Eb4"],.31,4,.1); s.chord(8,["Ab1","Eb3","G3","C4"],.31,4,.1); s.chord(12,["Eb2","Bb2","Ab3","Db4"],.29,4,.1); s.piano(10,"G4",.28,2); s.piano(14,"F4",.26,2)
    b=16; tune(s,"piano",b,t,v=.45)
    for i,c in enumerate(H): s.chord(b+i*4,c,.31,4.1,.04); s.piano(b+i*4+2.5,c[1+i%3],.2,1.6)
    b=48; R=[["Fb2","Cb3","Ab3","Eb4"],["Gb2","Db3","Bb3","Db4"],["Ab1","Eb3","C4","Eb4"],["Ab1","Eb3","C4","G4"],["Db2","Ab2","F3","C4"],["Db2","Ab2","Fb3","Cb4"],["C2","G2","Eb3","Bb3"],["Eb2","Bb2","Ab3","Db4"]]
    fix=lambda p:{"F":"E","C":"B"}[p[0]]+(str(int(p[2])-1) if p[0]=="C" else p[2]) if p[:2] in("Fb","Cb") else p
    R=[[fix(p) for p in c] for c in R]
    tune(s,"piano",b,"Ab4:1.5 B4:.5 Eb5:2 | Db5:2 Bb4:2 | C5:1.5 Eb5:.5 Ab5:2 | G5:2 Eb5:2 | F5:1.5 Eb5:.5 C5:2 | E5:1.5 Eb5:.5 B4:2 | Bb4:2 Eb5:2 | Db5:2 Bb4:2",v=.5)
    st=("cellos","violas","violins")
    for i,c in enumerate(R): s.chord(b+i*4,c,.35,4.1,.035); s.pad(b+i*4,c[1:],4,.3,bright=.4); [s.real(st[j],b+i*4,p,4.15,.28+.02*i) for j,p in enumerate(c[1:])]; s.sub(b+i*4,c[0],3.9,.36)
    # the strings have the tune, piano keeps the chords
    b=80; T=t.replace("C5:1 Bb4:3","Bb4:2 Eb5:2"); tune(s,"violins",b,T,v=.55); tune(s,"piano",b,T,v=.42,shift=12)
    ce=["Eb3","F3","Ab3","Bb3","F3","G3","F3","G3"]
    H2=[list(c) for c in H]; H2[7]=["Eb2","Bb2","G3","Db4"]
    for i,c in enumerate(H2): s.chord(b+i*4,c,.38,4.1,.03); s.pad(b+i*4,c[1:],4,.42,bright=.55); s.real("cellos",b+i*4,ce[i],4.15,.45); s.real("violas",b+i*4,c[3],4.15,.42); s.sub(b+i*4,c[0],3.9,.45); s.piano(b+i*4+2.5,c[2],.26,1.6)
    s.line("horn",b+16,"Ab3:4 | G3:4 | F3:2 Ab3:2 | Bb3:4",v=.34)
    b=112; tune(s,"piano",b,"r:.5 Eb4:.5 Bb4:1 C5:2 | Ab4:1.5 G4:.5 F4:2 | r:1 Eb4:1 E4:2 | Eb4:4",v=.38); s.marks=[(b+4,12,.35)]
    for i,c in enumerate([H[0],H[1],["Db2","Ab2","E3","B3"],["Ab1","Eb3","Bb3","C4"]]): s.chord(b+i*4,c,.28,4.1 if i<3 else 11,.07); s.pad(b+i*4,c[1:],4,.24-.03*i,bright=.25); s.real("cellos",b+i*4,mid(c[1]),4.1,.22)
    s.piano(b+14,"Ab5",.2,8)
    return s,dict(piano=0,pad=-10,violins=-3,violas=-9,cellos=-8,horn=-10,sub=-15),dict(wet=.5,room=3.8,wobble=1.4)
def lights():
    # 25 Far Lights. C with a raised fourth, 96: a pluck in groups of three over four, and a world opening up
    s=Song(96,25,.008); C={"C":["C2","G3","C4","D4","E4","G4"],"D/C":["C2","F#3","A3","D4","E4","A4"],"Am":["A1","G3","C4","D4","E4","B4"],"F":["F1","A3","C4","E4","G4","A4"],"G":["G1","G3","B3","D4","E4","B4"],"Em":["E2","G3","B3","D4","F#4","B4"],"Ab":["Ab1","Eb3","C4","Eb4","G4","Bb4"],"Bb":["Bb1","F3","C4","D4","F4","A4"]}
    order=[1,3,5,2,4,5]
    def run(b,c,v,br,n=16):
        for j in range(n):
            if v<.3 and j%6 in(3,): continue
            s.pluck(b+j*.5,mid(C[c][order[(j+int(b)*2)%6]])+12,v*(1.2 if (j+int(b)*2)%6==0 else .82),1.1,br)
    I2=["C","D/C","C","D/C"]
    for i,c in enumerate(I2): run(i*8,c,.24+.03*i,.2+.05*i); s.pad(i*8,C[c][1:4],8,.2+.05*i,a=3.5,bright=.2)
    s.piano(16,"C2",.3,8); s.piano(16,"G4",.32,6); s.piano(24,"C2",.3,8); s.piano(24,"A4",.32,4); s.piano(28,"F#4",.3,4)
    t="C5:3 G4:1 | D5:4 | E5:3 B4:1 | F#5:3 E5:1 | C5:3 E5:1 | D5:2 B4:2 | A4:2 C5:1 G5:1 | D5:4"; Q=["C","D/C","Am","F"]
    N=["C","G","Am","D/C","F","Em","F","G"]
    b=32; tune(s,"piano",b,t,v=.5)
    for i,c in enumerate(N): run(b+i*4,c,.36,.4,8); s.pad(b+i*4,C[c][1:5],4,.3,a=1.5,bright=.35); s.sub(b+i*4,mid(C[c][0])+(12 if mid(C[c][0])<31 else 0),3.8,.38); s.piano(b+i*4,mid(C[c][0])+(12 if mid(C[c][0])<31 else 0),.32,4)
    # lights come on, one after another
    b=64; tune(s,"piano",b,t,v=.55,shift=12); tune(s,"cellos",b,"E3:4 | D3:4 | C4:4 | D4:4 | C4:4 | B3:4 | A3:4 | G3:2 B3:2",v=.45); tune(s,"violas",b,"G3:4 | B3:4 | E4:4 | A3:4 | A3:4 | G3:4 | C4:4 | D4:4",v=.4)
    for i,c in enumerate(N): run(b+i*4,c,.42,.55,8); s.pad(b+i*4,C[c][1:5],4,.42,a=1.2,bright=.5); s.sub(b+i*4,mid(C[c][0])+(12 if mid(C[c][0])<31 else 0),3.8,.45); s.chord(b+i*4,[mid(C[c][0])+(12 if mid(C[c][0])<31 else 0)]+C[c][1:3],.34,4,.02); s.glass(b+i*4+2,mid(C[c][5])+12,.3,3)
    # the whole valley: Ab, Bb, C
    b=96; U=["Ab","Bb","C","G","Ab","Bb","Am","D/C"]; u="C5:3 Eb5:1 | D5:2 F5:2 | E5:3 G5:1 | D5:4 | C5:3 G5:1 | F5:2 D5:2 | E5:2 C5:1 E5:1 | F#5:4"
    tune(s,"violins",b,u,v=.6,shift=0); tune(s,"piano",b,u,v=.56,shift=12); tune(s,"horn",b,"Eb4:4 | D4:2 F4:2 | G4:4 | D4:4 | Eb4:4 | F4:2 D4:2 | E4:4 | A3:4",v=.45); tune(s,"cellos",b,"Ab3:4 | Bb3:4 | C4:4 | B3:4 | Ab3:4 | Bb3:4 | C4:4 | D4:4",v=.5); tune(s,"violas",b,"C4:4 | D4:4 | G3:4 | G3:4 | C4:4 | D4:4 | G3:4 | F#3:4",v=.45)
    for i,c in enumerate(U): run(b+i*4,c,.46,.65,8); s.pad(b+i*4,C[c][1:5],4,.5,a=1,bright=.65); s.sub(b+i*4,mid(C[c][0])+(12 if mid(C[c][0])<31 else 0),3.8,.55); s.chord(b+i*4,[mid(C[c][0])+(12 if mid(C[c][0])<31 else 0)]+C[c][1:4],.42,4,.02)
    # and then alone with it
    b=128; tune(s,"piano",b,"C5:3 G4:1 | D5:4 | E5:3 B4:1 | F#5:4 | A5:3 G5:1 | E5:4 | r:4",v=.42); s.marks=[(b+20,8,.35)]
    for i,c in enumerate(["C","G","Am","D/C","F","C","C"]): (run(b+i*4,c,.3-.035*i,.35-.04*i,8) if i<6 else None); s.pad(b+i*4,C[c][1:4],4,.3-.03*i,a=1.4,bright=.25); s.piano(b+i*4,mid(C[c][0])+(12 if mid(C[c][0])<31 else 0),.28,4.2 if i<6 else 10)
    s.piano(b+25,"E5",.22,8); s.piano(b+26.5,"D6",.18,7)
    return s,dict(piano=0,pluck=-6,pad=-7,sub=-11,glass=-13,cellos=-8,violas=-11,violins=-3,horn=-6),dict(wet=.48,room=4,echoes=dict(pluck=(60/96*.75,.36,4)),wobble=1.6)
SONGS=dict(dew=dew,still=still,stone=stone,field=field,rain=rain,home=home,lights=lights)
def rubs(s):
    # any two notes a half step (or a ninth less a half) apart that sound together for a beat or more, tune against the rest
    L=[(n,b,p,min(d,4.),v) for n,b,p,d,v in s.log]; out=[]
    for i,(n,b,p,d,v) in enumerate(L):
        for m,c,q,e,w in L[i+1:]:
            o=min(b+d,c+e)-max(b,c)
            if o>=.9 and abs(p-q) in(1,13): out.append((round(max(b,c),1),n,p,m,q,round(o,1)))
    return out
if __name__=="__main__":
    n=sys.argv[1]; calm.load_piano(); s,l,k=SONGS[n](); R=rubs(s); y,i=mix(s,l,**k); sf.write(os.path.join(os.environ.get("MUSIC_OUT","."),n+".wav"),y.astype("float32"),SR); print(n,i,"rubs",len(R),sorted(set(R))[:60])
