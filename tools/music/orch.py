# A small sampler and mixer: CC0 recorded instruments -> stereo music. How the game's music is made:
#   - put two CC0 sample sets side by side in a folder and name it in MUSIC_SAMPLES:
#       github.com/sgossner/VSCO-2-CE and github.com/facebookincubator/Meta-open-sound
#   - pip install numpy scipy soundfile pyloudnorm
#   - python3 songs.py first_light|campfire|horizon|lantern      (the first four pieces, note by note)
#     python3 calmsongs.py dew|still|stone|field|rain|home|lights (the seven calm ones; their players are in calm.py)
#   - both write a .wav into MUSIC_OUT (default: here); the game's files are those at -2.2 dB as Ogg Vorbis, quality 5
# The pieces were written by an AI (Claude) for this game: see docs/SOUND_CREDITS.md.
import numpy as np,soundfile as sf,re,glob,os
from scipy.signal import fftconvolve,butter,sosfilt,resample_poly
SR=44100; S=os.environ.get("MUSIC_SAMPLES","samples")+"/"; V=S+"VSCO-2-CE/"; M=S+"Meta-open-sound/systems/instruments/"
NM={n:i for i,n in enumerate("C C# D D# E F F# G G# A A# B".split())}
def mid(s):
    m=re.match(r"([A-G])([#sb]?)(-?\d)$",s); return NM[m[1]]+(1 if m[2] in("#","s") and m[2] else -1 if m[2]=="b" else 0)+12*(int(m[3])+1)
def f0(x,want):
    # period near the expected one, from the autocorrelation
    n=min(len(x),SR//2); y=x[:n]-x[:n].mean(); F=np.fft.rfft(y*np.hanning(n),2*n); a=np.fft.irfft(np.abs(F)**2)[:n]; a/=a[0]+1e-12; f=440*2**((want-69)/12); L=SR/f
    if want>79: # high notes: the strongest partial near the expected one, from a long spectrum
        A=np.abs(np.fft.rfft(y*np.hanning(n),8*n)); q=np.arange(len(A))*SR/(8*n); w=(q>f*.955)&(q<f*1.047); k=np.where(w)[0][np.argmax(A[w])]; return 69+12*np.log2(q[k]/440),A[k]/A.max()
    lo,hi=int(L*.955),int(np.ceil(L*1.047))+1
    if hi>=n-1 or lo<2: return want,0
    k=lo+int(np.argmax(a[lo:hi])); d=0
    if 0<k<n-1: q=a[k-1]-2*a[k]+a[k+1]; d=0 if q>=0 else float(np.clip(.5*(a[k-1]-a[k+1])/q,-.5,.5))
    return 69+12*np.log2(SR/(k+d)/440),a[k]
# name: glob, note regex, layer regex, sustain?, octave shift of the label, pan, level, reverb send
I={"violins":(V+"Strings/Violin Section/susVib/*.wav",r"susVib_([A-G]#?\d)_v(\d)",1),"violas":(V+"Strings/Viola Section/susvib/*.wav",r"susvib_([A-G]#?\d)_v(\d)",1),"cellos":(V+"Strings/Cello Section/susvib/*.wav",r"susvib_([A-G]#?\d)_v(\d)",1),
"bass":(V+"Strings/Solo Contrabass/SusVib/*.wav",r"SusVib_([A-G]#?\d)_v(\d)",1),"violin":(V+"Strings/Solo Violin/Arco Vib/*.wav",r"ArcoVib_([A-G]#?\d)_([pf])",1),"horn":(V+"Brass/F Horn/sus/*.wav",r"sus_([A-G]#?\d)_v(\d)",1),
"flute":(V+"Woodwinds/Flute/susvib/*.wav",r"susvib_([A-G]#?\d)_v(\d)",1),"oboe":(V+"Woodwinds/Oboe/Vib/*.wav",r"Vib_([A-G]#?\d)_v(\d)",1),"clarinet":(V+"Woodwinds/Clarinet/susLong/*.wav",r"susLong_([A-G]#?\d)_v(\d)",1),
"harp":(V+"Strings/Harp/*.wav",r"KSHarp_([A-G]#?\d)_(m?[pf])",0),"glock":(V+"Percussion/Glock/*.wav",r"medium_([A-G]#?\d)()",0),"pizz":(V+"Strings/Violin Section/Pizz/*.wav",r"Pizz_([A-G]#?\d)_v(\d)",0),"cpizz":(V+"Strings/Cello Section/pizzT/*.wav",r"pizzT_([A-G]#?\d)_v(\d)",0),"bpizz":(V+"Strings/Solo Contrabass/Pizz/*.wav",r"Pizz_([A-G]#?\d)_v(\d)",0),
"piano":(M+"meta-piano/ogg/*.ogg",r"Vel0([123])_([A-G]s?\d)",0),"guitar":(M+"meta-nylon-guitar/ogg/*Vel01Finger*.ogg",r"Finger_([A-G]s?\d)()",0)}
PAN={"violins":-.45,"violas":.2,"cellos":.42,"bass":.5,"violin":-.2,"horn":-.3,"flute":-.12,"oboe":.12,"clarinet":.18,"harp":-.5,"glock":.35,"pizz":-.4,"cpizz":.4,"bpizz":.45,"piano":0,"guitar":-.08}
_c={}; _g=np.random.default_rng(9)
def inst(n,verbose=False):
    if n in _c: return _c[n]
    g,r,sus=I[n]; fs=[(p,re.search(r,os.path.basename(p))) for p in sorted(glob.glob(g))]; fs=[(p,m) for p,m in fs if m]; Z=[]; votes=[]
    for p,m in fs:
        a,b=m[1],m[2]
        if n=="piano": a,b=b,a
        x,sr=sf.read(p,dtype="float32",always_2d=True)
        if sr!=SR: x=resample_poly(x,147,160) if sr==48000 else resample_poly(x,SR,sr)
        e=np.abs(x).max(1); k=np.argmax(e>.06*e.max()); x=x[max(0,k-int(.004*SR)):]; Z.append([mid(a),b,x])
    for z in Z[::max(1,len(Z)//10)]:
        seg=z[2][int((.35 if sus else .08)*SR):].mean(1); c={o:f0(seg,z[0]+o)[1] for o in(-12,0,12)}
        best=max(c.values()); votes.append(max(o for o in c if c[o]>.93*best)) # highest octave that still fits: the true period is the shortest
    off=max(set(votes),key=votes.count) if n not in("piano","guitar") else 0
    out=[]; lay=sorted({z[1] for z in Z},key=lambda s:"pp p mp mf f ff".split().index(s) if s and s[0] in "pmf" else s)
    for a,b,x in Z:
        seg=x[int((.35 if sus else .08)*SR):].mean(1); t,q=f0(seg,a+off); 
        if q<(.2 if a+off>79 else .55) or abs(t-a-off)>.6: t=a+off
        w=x[int(.25*SR):int(1.6*SR)] if sus else x[:int(.35*SR)]; rms=np.sqrt((w**2).mean()*2)+1e-9
        out.append((t,lay.index(b),x/rms*.1,rms))
    if verbose: print(n,"n",len(out),"octave",off,votes,"range",round(min(o[0] for o in out)),round(max(o[0] for o in out)),"layers",lay,"cents",[round(100*(o[0]-round(o[0]))) for o in out][:14],"sec",round(min(len(o[2]) for o in out)/SR,1),round(max(len(o[2]) for o in out)/SR,1))
    _c[n]=(out,sus,len(lay)); return _c[n]
def note(n,p,dur,v,rel=None):
    Z,sus,nl=inst(n); L=min(nl-1,int(v*nl)); L=min(L,1) if n=="piano" else L
    D=[abs(round(z[0])-p)+(0 if n=='harp' else .8*abs(z[1]-L)) for z in Z]; C=[z for z,d in zip(Z,D) if d<=min(D)+.01]; z=C[int(_g.integers(len(C)))]; r=2**((p-z[0])/12); x=z[2]; rel=rel or (.35 if sus else .5)
    need=int((dur+rel)*SR); have=int(len(x)/r)-2
    if sus and have<need+int(.1*SR):
        # hold the note: loop its steady middle with long crossfades
        a,b=int(len(x)*.35),int(len(x)*.8); seg=x[a:b]; f=len(seg)//3; w=np.linspace(0,1,f)[:,None]; y=x[:b].copy()
        while len(y)<(need+SR*.2)*r: y=np.concatenate([y[:-f],y[-f:]*np.cos(w*np.pi/2)+seg[:f]*np.sin(w*np.pi/2),seg[f:]])
        x=y; have=int(len(x)/r)-2
    m=min(need,have); t=np.arange(m)*r; i=t.astype(int); fr=(t-i)[:,None]; y=x[i]*(1-fr)+x[i+1]*fr
    k=min(int(rel*SR),m); y=y.copy(); y[m-k:]*=(np.cos(np.linspace(0,np.pi/2,k))**2)[:,None]
    if sus: T=np.linspace(0,1,m)[:,None]; y*=.86+.14*np.sin(np.pi*T)
    return y*(v**1.5)
def hall(sec=2.6,seed=3,bright=5200):
    g=np.random.default_rng(seed); n=int(sec*SR); t=np.arange(n)/SR; out=[]
    for c in range(2):
        w=g.standard_normal(n); lo=sosfilt(butter(2,500,"low",fs=SR,output="sos"),w); mi=sosfilt(butter(2,[500,2500],"band",fs=SR,output="sos"),w); hi=sosfilt(butter(2,[2500,bright],"band",fs=SR,output="sos"),w)
        y=.8*lo*np.exp(-6.9*t/sec)+mi*np.exp(-6.9*t/(sec*.85))+.7*hi*np.exp(-6.9*t/(sec*.5)); y*=np.minimum(1,t/.03); 
        for d,a in ((.013+.004*c,14),(.022-.003*c,-10),(.031+.005*c,8),(.047-.006*c,-6)): y[int(d*SR)]+=a
        y=np.concatenate([np.zeros(int(.018*SR)),y]); y=sosfilt(butter(1,140,"high",fs=SR,output="sos"),y); out.append(y/np.sqrt((y**2).sum()))
    return np.stack(out,1)
class Song:
    def __init__(s,bpm,seed=1,wet=.45,room=2.6): s.b=60/bpm; s.g=np.random.default_rng(seed); s.T={}; s.wet=wet; s.room=room; s.marks=[]; s.log=[]
    def add(s,n,beat,p,dur,v,gain=1,early=None,rel=None):
        p=mid(p) if isinstance(p,str) else p; sus=inst(n)[1]; e=early if early is not None else (.05 if sus else 0)
        s.log.append((n,beat,p,dur,v))
        t=max(0,s.time(beat)-e+s.g.normal(0,.007)); d=s.time(beat+dur)-s.time(beat); y=note(n,p,d,float(np.clip(v*(1+s.g.normal(0,.04)),.05,1)),rel)*gain
        s.T.setdefault(n,[]).append((int(t*SR),y))
    def time(s,beat):
        # slow the last bars down a little
        t=beat*s.b
        for a,l,k in s.marks:
            if beat>a: u=min(beat-a,l); t+=s.b*k*u*u/(2*l)+(s.b*k*(beat-a-l) if beat>a+l else 0)
        return t
    def line(s,n,beat,txt,v=.6,gain=1,shift=0,leg=1.04):
        b=beat
        for w in txt.split():
            if w=="|": continue
            p,d=w.split(":"); d=float(d); 
            if p!="r": s.add(n,b,mid(p)+shift,d*leg,v*(1.06 if (b-beat)%4==0 else 1),gain)
            b+=d
        return b
    def hit(s,path,beat,g,pan=0,key=None,cut=None,rev=False,length=None):
        x,sr=sf.read(V+path,dtype="float32",always_2d=True); 
        if x.shape[1]==1: x=np.repeat(x,2,1)
        if sr!=SR: x=resample_poly(x,147,160) if sr==48000 else resample_poly(x,SR,sr)
        x=x/np.abs(x).max()*g
        if length: k=int(length*SR); x=x[:k]; f=min(k,len(x)); x[-f//4:]*=np.linspace(1,0,len(x[-f//4:]))[:,None]
        t=int(s.time(beat)*SR); s.T.setdefault("perc",[]).append((max(0,t),x))
    def timp(s,beat,key,g,roll=None):
        # timpani, retuned to the note asked for; roll = beats of roll that end on this beat
        if not hasattr(s,"_t"):
            s._t=[]
            for k in range(1,6):
                x,_=sf.read(glob.glob(V+f"Percussion/Timpani/Timpani{k}_Hit_v3_rr1_Sum.wav")[0],dtype="float32",always_2d=True); y=x[int(.15*SR):int(1.2*SR)].mean(1); A=np.abs(np.fft.rfft(y*np.hanning(len(y)),1<<18)); q=np.arange(len(A))*SR/(1<<18); w=(q>60)&(q<190); s._t.append(69+12*np.log2(q[np.where(w)[0][np.argmax(A[w])]]/440))
        p=mid(key); k=int(np.argmin([abs(a-p) for a in s._t])); r=2**((p-s._t[k])/12)
        x,_=sf.read(glob.glob(V+(f"Percussion/Timpani/Rolls/Timpani{k+1}_Roll_v5*" if roll else f"Percussion/Timpani/Timpani{k+1}_Hit_v3_rr1*"))[0],dtype="float32",always_2d=True)
        a=np.arange(int(len(x)/r)-2)*r; i=a.astype(int); x=x[i]*(1-(a-i))[:,None]+x[i+1]*(a-i)[:,None]; x=np.repeat(x,2,1) if x.shape[1]==1 else x; x=x/np.abs(x).max()*g
        t0=s.time(beat-roll) if roll else s.time(beat)
        if roll: m=min(len(x),int((s.time(beat)-t0+.25)*SR)); x=x[:m]*np.linspace(.12,1,m)[:,None]**1.6; x[-int(.25*SR):]*=np.linspace(1,0,int(.25*SR))[:,None]
        s.T.setdefault("perc",[]).append((int(t0*SR),x))
    def clashes(s,lead):
        # long half-step rubs between a tune and what sounds under it
        out=[]
        for n,b,p,d,v in s.log:
            if n not in lead or d<1: continue
            for m,c,q,e,w in s.log:
                if (m,c,q)!=(n,b,p) and min(b+d,c+e)-max(b,c)>=.95 and abs(p-q)%12 in(1,11) and abs(p-q)<26 and p!=q: out.append((n,round(b,1),p,m,round(c,1),q,round(d,1)))
        return out
    def mix(s,lev,tail=4.0,lufs=-17):
        import pyloudnorm as pyln
        end=max(t+len(y) for v in s.T.values() for t,y in v)+int(tail*SR); dry=np.zeros((end,2)); send=np.zeros((end,2)); m=pyln.Meter(SR); info={}
        for n,ev in s.T.items():
            b=np.zeros((end,2))
            for t,y in ev:
                if y.shape[1]==1: y=np.repeat(y,2,1)
                b[t:t+len(y)]+=y
            pn=PAN.get(n,0); mo=b.mean(1,keepdims=True); si=(b-mo)*(.7 if n!="piano" else .8); th=(pn+1)*np.pi/4; b=np.concatenate([mo*np.cos(th),mo*np.sin(th)],1)*1.3+si
            if n in("violins","violin","oboe"): b=b-.35*sosfilt(butter(2,[2200,5200],"band",fs=SR,output="sos"),b,axis=0) # take the edge off
            if n in("cellos","violas","piano"): b=sosfilt(butter(1,60,"high",fs=SR,output="sos"),b,axis=0)
            g=10**(lev.get(n,0)/20); b*=g; dry+=b; send+=b*{"piano":.8,"guitar":.55,"bass":.5,"perc":.9}.get(n,1.0); info[n]=round(m.integrated_loudness(b),1) if len(b)>SR else 0
        ir=hall(s.room); w=np.stack([fftconvolve(send[:,c],ir[:,c])[:end] for c in(0,1)],1); y=dry*(1-.35*s.wet)+w*s.wet
        y=sosfilt(butter(2,28,"high",fs=SR,output="sos"),y,axis=0); q=SR//10; e=np.sqrt((y[:len(y)//q*q].reshape(-1,q,2)**2).mean((1,2))); a=np.where(e>1.2e-3*np.abs(y).max())[0]; y=y[a[0]*q:(a[-1]+1)*q]
        # a slow hand on the fader: lift the quiet parts a little, so they carry on a phone
        q=SR//10; e=np.sqrt((y[:len(y)//q*q].reshape(-1,q,2)**2).mean((1,2))); w=np.hanning(61); w/=w.sum(); r=np.sqrt(np.convolve(np.pad(e**2,(30,30),"edge"),w,"valid")); g=(np.maximum(r,r.max()*.08)/r.max())**-.35; y*=np.interp(np.arange(len(y)),np.arange(len(g))*q+q/2,g)[:,None]
        y*=10**((lufs-m.integrated_loudness(y))/20); e=np.abs(y).max(1); W=441; from numpy.lib.stride_tricks import sliding_window_view as sw
        g=np.minimum(1,.85/np.maximum(sw(np.pad(e,(W,W)),2*W+1).max(1),1e-9)); g=np.convolve(np.pad(g,(W//2,W//2),"edge"),np.ones(W)/W,"valid")[:len(y)]; y*=g[:,None]
        k=int(1.5*SR); y[-k:]*=np.linspace(1,0,k)[:,None]; print({k:float(v) for k,v in info.items()},"limiter dB",round(20*np.log10(g.min()),1),"sec",round(len(y)/SR)); return y
if __name__=="__main__":
    import sys
    for n in (sys.argv[1:] or I): inst(n,True)
