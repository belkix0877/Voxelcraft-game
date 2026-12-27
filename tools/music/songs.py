import os,sys,numpy as np,soundfile as sf
from orch import *
def pad(s,b,ch,dur,v,parts=("violins","violas","cellos"),g=1):
    # ch: notes from low to high; spread over the sections
    for i,p in enumerate(ch): s.add(parts[min(i*len(parts)//len(ch),len(parts)-1)],b,p,dur*1.03,v,g)
def arp(s,n,b,ch,pat,step,v,ring=2.5):
    for k,i in enumerate(pat):
        if i is None: continue
        s.add(n,b+k*step,ch[i],ring,v*(1.12 if k==0 else .92 if k%2 else 1))
def swell(s,b,length,g=.25):  # suspended cymbal, played backwards into the beat
    pass
def first_light():
    # menu: dawn. D major, 4/4. The Highloam tune: A D E F# | B . A F#
    s=Song(70,seed=11,wet=.55,room=3.0)
    H=[("D2",["A2","D3","F#3","A3","D4","E4"]),("G1",["B2","D3","G3","A3","B3","F#4"]),("B1",["B2","D3","F#3","A3","D4","F#4"]),("A1",["A2","D3","E3","A3","C#4","E4"])]
    st={"D":["D3","A3","F#4","A4"],"G":["G2","D3","B3","D4","G4"],"Bm":["B2","F#3","D4","F#4"],"A":["A2","E3","C#4","E4"],"Em":["E3","B3","G4","B4"],"D/F#":["F#2","A3","D4","F#4"],"Asus":["A2","E3","D4","E4"]}
    # 0-4: piano alone, high and slow
    for i,(bs,c) in enumerate(H[:3]+[H[3]]):
        s.add("piano",i*4,bs,4.2,.34); arp(s,"piano",i*4,c,[0,2,4,5,None,4,2,None],.5,.33)
    pad(s,8,["A4","D5"],4,.2,("violins","violins")); pad(s,12,["A4","C#5"],4,.22,("violins","violins"))
    # A theme, piano, soft strings under it
    t1="A4:1 D5:1 E5:1 F#5:1 | B5:2.5 A5:.5 F#5:1 | D5:2 F#5:1 E5:1 | E5:3 A4:1"; t2="A4:1 D5:1 E5:1 F#5:1 | G5:1.5 F#5:.5 E5:1 D5:1 | B4:1.5 D5:.5 E5:2 | D5:4"
    P1=["D","G","Bm","A"]; P2=["D","G","Em","D"]; bas={"D":"D2","G":"G1","Bm":"B1","A":"A1","Em":"E2","D/F#":"F#1","Asus":"A1"}
    ar={"D":["D3","F#3","A3","D4"],"G":["G2","D3","B3","D4"],"Bm":["B2","F#3","B3","D4"],"A":["A2","E3","A3","C#4"],"Em":["E3","G3","B3","E4"],"D/F#":["F#2","D3","A3","D4"],"Asus":["A2","E3","A3","D4"]}
    b=16
    s.line("piano",b,t1,.5); s.line("piano",b+16,t2,.5)
    for i,c in enumerate(P1+P2):
        s.add("piano",b+i*4,bas[c],4,.36); arp(s,"piano",b+i*4,ar[c],[0,1,2,3,2,3,1,2],.5,.27,1.5); pad(s,b+i*4,st[c],4,.26 if i<4 else .33)
        if i>=4: s.add("bass",b+i*4,bas[c],4,.3)
    # B: flute sings, harp under it, horn answers
    b=48; m="F#5:2 D5:1 B4:1 | D5:3 B4:1 | A4:1 D5:1 F#5:2 | E5:3 C#5:1 | B4:1 D5:1 G5:2 | F#5:1.5 E5:.5 D5:2 | G5:1 F#5:1 E5:1 B4:1 | D5:2 C#5:2"
    PB=["Bm","G","D/F#","A","G","D/F#","Em","Asus"]; s.line("flute",b,m,.55)
    for i,c in enumerate(PB):
        arp(s,"harp",b+i*4,ar[c]+[mid(ar[c][1])+12,mid(ar[c][2])+12],[0,1,2,3,None,None,None,None] if c=='Asus' else [0,1,2,3,4,5,4,2],.5,.45,2.5 if c!='Asus' else 1); (pad(s,b+i*4,st[c],4,.3+.02*i) if c!='Asus' else (pad(s,b+i*4,st[c],2,.42),pad(s,b+i*4+2,st['A'],2,.46),arp(s,'harp',b+i*4+2,['C#4','E4','A4','C#5'],[0,1,2,3],.5,.5))); s.add("bass",b+i*4,bas[c],4,.35)
    s.line("horn",b+6,"D4:1 F#4:1",.35); s.line("horn",b+14,"E4:1 A4:1",.38); s.line("horn",b+24,"B3:2 D4:2 | A3:2 C#4:2",.42)
    # full theme: violins, horn below, harp and bass, timpani
    b=80
    s.hit("VSCO 1 Percussion/varMetal/Cymbals/susp/"+SW,b-SWL/s.b,.5,length=None); s.timp(b,"A2",.16,3); s.timp(b,"D2",.2)
    s.line("violins",b,t1,.85,1.15); s.line("violins",b+16,t2.replace("D5:4","D5:2 A5:2"),.85,1.15); s.line("violin",b,t1,.6,.6); s.line("violin",b+16,t2,.6,.6)
    s.line("horn",b,"F#4:4 | G4:2.5 F#4:.5 D4:1 | F#4:2 A4:1 G4:1 | A4:3 r:1 | F#4:4 | G4:3 F#4:1 | E4:2 G4:2 | F#4:4",.6); s.line("flute",b,t1,.5,.6,12-12)
    for i,c in enumerate(P1+P2):
        arp(s,"harp",b+i*4,ar[c]+[mid(ar[c][1])+12,mid(ar[c][2])+12],[0,1,2,3,4,5,4,3],.5,.5); pad(s,b+i*4,st[c],4,.62,("cellos","violas","violas"),.9); s.add("bass",b+i*4,bas[c],4,.6); s.add("piano",b+i*4,bas[c],4,.5)
        s.add("cellos",b+i*4,mid(bas[c])+12,4,.6)
    # home: piano and one violin note
    b=112; s.marks=[(b+4,12,.35)]
    for i,(bs,c) in enumerate([("G1",["G2","D3","B3","F#4"]),("D2",["A2","F#3","D4","A4"]),("G1",["G2","D3","B3","D4"]),("D2",["A2","D3","F#3","A3"])]):
        s.add("piano",b+i*4,bs,4.5,.34); arp(s,"piano",b+i*4,c,[0,1,2,3],1,.34,3); pad(s,b+i*4,[c[0],c[2],c[3]],4,.3-.04*i)
    s.line("piano",b,"A4:1 D5:1 E5:1 F#5:1 | A5:4 | r:1 E5:1 D5:2 | D5:4",.42); s.add("glock",b+12,"A5",3,.2)
    return s,{"piano":0,"violins":-7,"violas":-9,"cellos":-9,"bass":-10,"flute":-3,"harp":-5,"horn":-6,"violin":-11,"perc":-15,"glock":-6}
def campfire():
    # by the fire: G major, 6/8. Guitar, fiddle, clarinet, soft strings
    s=Song(63*1.5,seed=5,wet=.4,room=2.0); C={"G":["G2","B2","D3","G3","B3","D4"],"C":["C3","E3","G3","C4","E4","G4"],"Em":["E2","B2","E3","G3","B3","E4"],"D":["D3","A3","D4","F#4","A4","D4"],"Am":["A2","E3","A3","C4","E4","A4"],"F":["F2","C3","F3","A3","C4","F4"],"D/F#":["F#2","A2","D3","A3","D4","F#4"]}
    pat=[0,3,4,5,4,3]; pat2=[0,2,4,5,3,4]
    def g(b,c,v=.5,p=None): arp(s,"guitar",b,C[c],p or pat,.5,v,1.8)
    b=0
    for i,c in enumerate(["G","C","G","D"]): g(b+i*3,c,.42)
    A=["G","C","Em","D","G","C","D","G"]; a="D5:1.5 B4:.5 D5:1 | E5:1.5 D5:.5 G4:1 | B4:1.5 A4:.5 G4:1 | A4:3 | D5:1.5 B4:.5 D5:1 | G5:1.5 E5:.5 D5:1 | B4:1 A4:1 F#4:1 | G4:3"
    B=["Em","C","G","D/F#","Em","C","Am","D"]; bb="G5:1.5 F#5:.5 E5:1 | E5:1 D5:1 C5:1 | B4:1.5 D5:.5 G5:1 | F#5:3 | G5:1.5 A5:.5 B5:1 | A5:1 G5:1 E5:1 | C5:1 E5:1 A5:1 | E5:1 F#5:2"
    b=12; s.line("violin",b,a,.5)
    for i,c in enumerate(A): g(b+i*3,c)
    b=36; s.line("clarinet",b,a,.5,1,0); s.line("violin",b+9,"D4:1 F#4:1 A4:1",.35)
    for i,c in enumerate(A): g(b+i*3,c); pad(s,b+i*3,[C[c][0],C[c][3],C[c][4]],3,.28,("cellos","violas","violas")); s.add("bpizz",b+i*3,mid(C[c][0]) - (12 if mid(C[c][0])>43 else 0),1.5,.5)
    b=60; s.line("violin",b,bb,.68); s.line("clarinet",b,"B4:3 | G4:3 | D4:3 | A4:3 | B4:3 | C5:3 | A4:3 | C5:3",.42)
    for i,c in enumerate(B): g(b+i*3,c,.55,pat2); pad(s,b+i*3,[C[c][0],C[c][3],C[c][4],C[c][5]],3,.38,("cellos","violas","violins","violins")); s.add("bpizz",b+i*3,mid(C[c][0]) - (12 if mid(C[c][0])>43 else 0),1.5,.6); s.add("harp",b+i*3,C[c][5],3,.4); s.add("harp",b+i*3+1.5,C[c][4],2,.35)
    b=84; s.line("violin",b,a,.72); s.line("flute",b,a,.5,.8,12 if False else 0); s.line("cellos",b,"G3:3 | G3:2 E3:1 | G3:3 | F#3:3 | G3:3 | E3:3 | D3:3 | G3:3",.5)
    for i,c in enumerate(A): g(b+i*3,c,.56,pat2); pad(s,b+i*3,[C[c][3],C[c][4],C[c][5]],3,.42,("violas","violins","violins")); s.add("bpizz",b+i*3,mid(C[c][0]) - (12 if mid(C[c][0])>43 else 0),1.5,.62); s.add("harp",b+i*3,C[c][5],3,.45)
    b=108; s.marks=[(b+6,6,.4)]
    for i,c in enumerate(["C","G","C"]): g(b+i*3,c,.42-.04*i); pad(s,b+i*3,[C[c][0],C[c][3],C[c][4]],3,.28-.04*i,("cellos","violas","violas"))
    s.line("violin",b,"E5:1.5 D5:.5 C5:1 | B4:3",.42); s.line("clarinet",b+6,"G4:1 A4:1 C5:1",.35); arp(s,"guitar",b+9,["G2","D3","G3","B3","D4","G4"],[0,1,2,3,4,5],.18,.42,5); pad(s,b+9,["G3","B3","D4"],4.5,.24,("cellos","violas","violas"))
    return s,{"guitar":-2,"violin":-4,"clarinet":-1,"flute":-9,"cellos":-6,"violas":-6,"violins":-8,"bpizz":-2,"harp":-6}
def horizon():
    # the big one: 104 bpm, D with the flat seventh. Pizzicato road, horn call, full orchestra
    s=Song(104,seed=8,wet=.4,room=2.5); st={"D":["D3","A3","F#4","A4","D5"],"C":["C3","G3","E4","G4","C5"],"G":["G2","D3","B3","G4","B4"],"Bm":["B2","F#3","D4","F#4","B4"],"A":["A2","E3","C#4","E4","A4"],"As":["A2","E3","D4","E4","A4"],"Em":["E3","B3","E4","G4","B4"],"F":["F2","C3","A3","F4","C5"],"Bb":["Bb2","F3","D4","F4","Bb4"]}
    tm={"D":2,"A":3,"G":3}
    def road(b,c,v,full=False):
        q=[mid(x) for x in st[c]]; r=q[0]; 
        for k,p in enumerate([r,q[1],r+12,q[1],r,q[1],r+12,r+14 if c in"DCG" else q[1]]): s.add("cpizz",b+k*.5,p,.6,v*(1.15 if k in(0,3,6) else .85))
        if full:
            for k,p in enumerate([q[2],None,q[3],q[2],None,q[3],q[2],q[3]]):
                if p: s.add("pizz",b+k*.5,p,.5,v*.9)
        s.add("bass" if full else "bpizz",b,r-12 if r>43 else r,3.9 if full else 1.5,v)
    def drum(b,v):
        for k,g in((0,1),(1.5,.55),(2.5,.7)): s.hit("VSCO 1 Percussion/drums/bass/bdrum_mp_1.wav",b+k,v*g,length=1.6)
    for i,c in enumerate(["D","D","C","G"]): road(i*4,c,.52+.02*i)
    call="A3:1.5 D4:.5 E4:1 F#4:1 | E4:1.5 D4:.5 C4:2 | D4:1.5 E4:.5 G4:1 F#4:.5 E4:.5 | D4:4"; P=["D","C","G","D"]
    b=16; s.line("horn",b,call,.55)
    for i,c in enumerate(P): road(b+i*4,c,.52); 
    b=32; s.line("horn",b,call.replace("| D4:4","| A4:4"),.62); s.line("oboe",b,"r:4 | G5:1.5 E5:.5 C5:2 | r:4 | E5:1 F#5:1 E5:1 C#5:1",.45)
    for i,c in enumerate(["D","C","G","A"]): road(b+i*4,c,.6,True); pad(s,b+i*4,st[c][1:4],4,.36,("violas","violas","violins")); drum(b+i*4,.22)
    # tune
    b=48; T1="A4:1.5 D5:.5 E5:1 F#5:1 | G5:1.5 F#5:.5 E5:2 | D5:1.5 E5:.5 G5:1 B5:1 | A5:4 | B5:1.5 A5:.5 F#5:1 D5:1 | E5:1.5 F#5:.5 G5:2 | G5:1 E5:1 D5:1 B4:1 | D5:2 C#5:2"; PT=["D","C","G","D","Bm","C","G","As"]
    s.hit(CY+SW,b-SWL/s.b,.45); s.line("violins",b,T1,.75,1.1); s.line("horn",b,"D4:4 | E4:4 | D4:2 G4:2 | F#4:4 | F#4:4 | G4:4 | G4:2 D4:2 | E4:4",.55); s.line("flute",b+16,"B5:1.5 A5:.5 F#5:1 D5:1 | E5:1.5 F#5:.5 G5:2 | G5:1 E5:1 D5:1 B4:1 | D5:2 C#5:2",.5)
    for i,c in enumerate(PT): road(b+i*4,c,.62,True); (pad(s,b+i*4,st[c][:4],4,.5,("cellos","violas","violas")) if c!="As" else (pad(s,b+28,st["As"][:4],2,.52,("cellos","violas","violas")),pad(s,b+30,st["A"][:4],2,.52,("cellos","violas","violas")))); drum(b+i*4,.32)
    # quiet valley: harp, clarinet, one violin
    b=80; q="F#4:2 A4:1 B4:1 | A4:3 F4:1 | G4:2 D5:1 C5:1 | A4:4"; 
    for i,(c,v) in enumerate([("Bb",.3),("F",.3),("G",.3),("D",.32),("Bb",.36),("C",.42),("A",.48),("A",.55)]):
        a=[mid(x) for x in st[c]]; arp(s,"harp",b+i*4,[a[0],a[1],a[2],a[3],a[4],a[3]+12],[0,1,2,3,4,5,4,3],.5,.45); pad(s,b+i*4,st[c][:4],4,v)
        if i>3: s.add("bass",b+i*4,a[0]-12 if a[0]>43 else a[0],4,v)
    s.line("clarinet",b,"F4:2 Bb4:1 D5:1 | C5:3 A4:1 | B4:2 D5:1 G5:1 | F#5:4",.5); s.line("violin",b+16,"F5:2 Bb5:1 A5:1 | G5:2 E5:1 G5:1 | A5:2 G5:1 E5:1 | C#5:4",.6); s.line("horn",b+24,"A3:1 C#4:1 E4:2 | A4:4",.5)
    # everyone
    b=112; s.hit(CY+SW,b-SWL/s.b,.7); s.timp(b,"A2",.35,4); s.timp(b,"D2",.45); s.hit(CY+"susp_hit_softmall_f.wav",b,.3)
    s.line("violins",b,T1,.95,1.2); s.line("violins",b,T1,.8,.6,-12); s.line("flute",b,T1,.7,.8,0); s.line("violin",b,T1,.8,.5,12 if False else 0)
    s.line("horn",b,"A3:1.5 D4:.5 E4:1 F#4:1 | E4:1.5 D4:.5 C4:2 | D4:1.5 E4:.5 G4:1 F#4:.5 E4:.5 | D4:4 | F#4:4 | G4:4 | B4:2 G4:2 | A4:4",.85,1.2)
    for i,c in enumerate(PT): road(b+i*4,c,.75,True); (pad(s,b+i*4,st[c][:4],4,.8,("cellos","violas","violas"),1) if c!="As" else (pad(s,b+28,st["As"][:4],2,.8,("cellos","violas","violas")),pad(s,b+30,st["A"][:4],2,.85,("cellos","violas","violas")))); drum(b+i*4,.5); arp(s,"harp",b+i*4,[mid(x) for x in st[c]],[0,1,2,3,4,3,2,1],.5,.5)
    # last lift: G, A, Bb, C, D
    b=144; s.marks=[(b+12,4,.35)]; 
    for i,(c,t) in enumerate([("G","B5"),("A","C#6"),("Bb","D6"),("C","E6")]): pad(s,b+i*4,st[c][:4],4,.85,("cellos","violas","violas")); s.add("violins",b+i*4,t,4.1,.95,1.2); s.add("horn",b+i*4,st[c][2],2,.8); s.add("horn",b+i*4+2,st[c][3],2.05,.85); s.add("bass",b+i*4,st[c][0],4,.8); drum(b+i*4,.5); arp(s,"harp",b+i*4,[mid(x) for x in st[c]],[0,1,2,3,4,3,2,3],.5,.55)
    s.timp(b+16,"C3",.4,4); s.timp(b+16,"D2",.6); s.hit(CY+SW,b+16-SWL/s.b,.7)
    b=160; s.hit(CY+"susp_hit_softmall_ff.wav",b,.4); s.hit("VSCO 1 Percussion/drums/bass/bdrum_ff_1.wav",b,.5)
    pad(s,b,["D2","A2","D3","A3","F#4","A4"],9,.9,("cellos","cellos","violas")); s.add("violins",b,"D6",9,.95,1.1); s.add("violins",b,"F#5",9,.9); s.add("horn",b,"D4",9,.85); s.add("horn",b,"F#4",9,.85); s.add("bass",b,"D2",9,.85); arp(s,"harp",b,["D3","A3","D4","F#4","A4","D5","F#5","A5"],range(8),.125,.6,6)
    return s,{"cpizz":-3,"pizz":-9,"bpizz":-4,"bass":-8,"horn":-6,"violins":-3,"violas":-8,"cellos":-8,"flute":-9,"oboe":-9,"clarinet":-6,"violin":-8,"harp":-6,"perc":-9}
def lantern():
    # night, a world to yourself: piano with long rests, almost nothing under it. F# minor / A major
    s=Song(58,seed=21,wet=.6,room=3.4); b=0
    X=[(["F#2","C#3"],["A3","E4"],"C#5:3 r:1"),(["D2","A2"],["F#3","C#4"],"A4:1 B4:1 C#5:2"),(["A1","E2"],["C#4","E4"],"E5:3 r:1"),(["E2","B2"],["G#3","B3"],"D5:1 C#5:1 B4:2"),
       (["F#2","C#3"],["A3","E4"],"C#5:2 F#5:2"),(["D2","A2"],["F#3","E4"],"E5:1.5 C#5:.5 A4:2"),(["B1","F#2"],["D4","A4"],"B4:1 C#5:1 D5:1 F#5:1"),(["E2","B2"],["A3","D4"],"E5:4"),
       (["D2","A2"],["F#3","C#4"],"F#5:2 E5:1 C#5:1"),(["A1","E2"],["C#4","E4"],"E5:1 C#5:1 A4:2"),(["B1","F#2"],["D4","A4"],"D5:1 E5:1 F#5:2"),(["F#2","C#3"],["A3","E4"],"C#5:4"),
       (["D2","A2"],["F#3","C#4"],"A5:2 F#5:1 E5:1"),(["A1","E2"],["B3","E4"],"C#5:2 E5:2"),(["E2","B2"],["G#3","D4"],"B4:1 C#5:1 B4:.5 A4:1.5"),(["A1","E2"],["C#4","E4"],"A4:4"),
       (["D2","A2"],["F#3","E4"],"r:2 A5:2"),(["A1","E2"],["C#4","B4"],"r:1 E6:1 C#6:2"),(["D2","A2"],["F#3","C#4"],"r:2 E5:1 A5:1"),(["A1","E2"],["B3","E4"],"r:1 C#5:1 A4:2")]
    s.marks=[(68,10,.35)]
    for i,(l,m,t) in enumerate(X):
        v=.3 if i<4 else .38 if i<12 else .44 if i<16 else .3
        s.add("piano",b,l[0],5,v); s.add("piano",b+1,l[1],4,v*.85); s.add("piano",b+1.5,m[0],3.5,v*.8); s.add("piano",b+(2.5 if i%2 else 2),m[1],3,v*.8); s.line("piano",b,t,v*1.3,1.1,0,1.8)
        if i>=4: pad(s,b,[l[1],m[0],m[1]],4,.2+(.08 if 8<=i<16 else 0),("cellos","violas","violins"))
        if i in(7,11,15): s.line("clarinet",b+1,{7:"B4:1 A4:2",11:"E4:1 F#4:2",15:"C#5:1 B4:2"}[i],.35)
        if i>=16 or i in (2,10): s.add("glock",b+3,{2:"B5",10:"A5"}.get(i,"E6" if i%2 else "C#6"),3,.2)
        b+=4
    s.add("piano",b,"A1",9,.3); s.add("piano",b,"E3",9,.26); s.add("piano",b+.5,"C#4",9,.26); s.add("piano",b+1,"A4",9,.32); pad(s,b,["A2","E3","C#4"],6,.18,("cellos","violas","violas"))
    return s,{"piano":0,"violins":-9,"violas":-8,"cellos":-8,"clarinet":-5,"glock":-9}
CY="VSCO 1 Percussion/varMetal/Cymbals/susp/"
SWS=[p for p in sorted(os.listdir(V+CY)) if "roll" in p.lower() or "cres" in p.lower() or "swell" in p.lower()]
SW="susp_hit_softmall_roll2_cresc.wav"
x,_sr=sf.read(V+CY+SW,always_2d=True); e=np.abs(x).max(1); SWL=float(np.argmax(e))/_sr
if __name__=="__main__":
    n=sys.argv[1]; print(n); s,l=globals()[n](); print("rubs",s.clashes(("piano","flute","violins","violin","horn","clarinet","oboe") if n!="lantern" else ("piano",))[:24]); y=s.mix(l); sf.write(os.path.join(os.environ.get("MUSIC_OUT","."),n+".wav"),y.astype("float32"),SR)
