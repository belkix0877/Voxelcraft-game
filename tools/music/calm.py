# a quiet band: soft piano (CC0 recordings), sounds made from sines, a few CC0 orchestra players
import numpy as np,soundfile as sf,glob,re,os,sys
from scipy.signal import fftconvolve,butter,sosfilt,resample_poly,sosfiltfilt
import orch
from orch import SR,mid,V,M,hall,f0
import pyloudnorm as pyln
TAU=2*np.pi; hz=lambda p:440*2**((p-69)/12)
P={}
def load_piano():
    # one layer only (the second softest), so no note jumps out because another recording was picked
    for f in sorted(glob.glob(M+"meta-piano/ogg/*Vel02_*.ogg")):
        p=mid(re.search(r"Vel02_([A-G]s?\d)",f)[1]); x,sr=sf.read(f,dtype="float32",always_2d=True)
        if sr!=SR: x=resample_poly(x,147,160) if sr==48000 else resample_poly(x,SR,sr)
        e=np.abs(x).max(1); k=int(np.argmax(e>.05*e.max())); x=x[max(0,k-int(.004*SR)):]
        t,q=f0(x[int(.08*SR):].mean(1),p); t=t if abs(t-p)<.35 and q>.4 else p
        P.setdefault(p,[]).append((t,x,np.sqrt((x[:int(.5*SR)]**2).mean()*2)))
def env(m,a,r,shape=1.):
    e=np.ones(m); a=min(a,m//2); r=min(r,m-a); e[:a]=np.sin(np.linspace(0,np.pi/2,a))**2; e[m-r:]*=np.cos(np.linspace(0,np.pi/2,r))**2; return e
class Song:
    def __init__(s,bpm,seed,loose=.012): s.b=60/bpm; s.g=np.random.default_rng(seed); s.T={}; s.log=[]; s.marks=[]; s.loose=loose
    time=orch.Song.time
    def put(s,ch,t,y):
        s.T.setdefault(ch,[]).append((max(0,int(t*SR)),y))
    def when(s,beat,k=1): return s.time(beat)+float(np.clip(s.g.normal(0,s.loose*k),-.03,.03))
    def piano(s,beat,p,v=.4,dur=8,late=0,ch="piano",dark=1.):
        p=mid(p) if isinstance(p,str) else p; s.log.append((ch,beat,p,dur,v)); Z=P[p]; t0,x,rms=Z[int(s.g.integers(len(Z)))]
        v=float(np.clip(v*(1+s.g.normal(0,.07)),.08,.95)); r=2**((p-t0)/12); d=s.time(beat+dur)-s.time(beat); m=min(int((d+.6)*SR),int(len(x)/r)-2)
        a=np.arange(m)*r; i=a.astype(int); y=x[i]*(1-(a-i))[:,None]+x[i+1]*(a-i)[:,None]; y=y/rms*.1
        # felt: the softer the touch, the darker the tone; high notes keep a little more
        c=min(12000,(1900+7500*v)*dark*(1+max(0,p-60)/40)); y=sosfilt(butter(1,c,"low",fs=SR,output="sos"),y,axis=0)
        y=y*env(m,int(.003*SR),int(.55*SR))[:,None]*v**1.3*10**(-(max(0,p-76)*.12+max(0,48-p)*.13)/20)
        # a gentle place across the room, low left to high right
        w=(p-60)/48*.25; y=y*np.array([1-w,1+w]); s.put(ch,s.when(beat)+late,y)
    def chord(s,beat,ps,v,dur=4,roll=.022,ch="piano",**k):
        for i,p in enumerate(ps): s.piano(beat,p,v*(1 if i==0 else .84 if i<len(ps)-1 else .95),dur,late=i*roll*s.g.uniform(.7,1.4),ch=ch,**k)
    def line(s,ch,beat,txt,v=.45,shift=0,ring=1.6,bar=4,**k):
        b=beat
        for w in txt.split():
            if w=="|": continue
            p,d=w.split(":"); d=float(d)
            if p!="r":
                q=mid(p)+shift; u=v*(1.07 if abs((b-beat)%4)<.01 else 1)
                if ch=="piano": s.piano(b,q,u,max(d,min(d*ring,bar-(b-beat)%bar+.1)),**k) # the pedal lifts where the chord changes
                elif ch in("glass","ep","pluck"): getattr(s,ch)(b,q,u,**k)
                else: s.real(ch,b,q,d*1.05,u,**k)
            b+=d
        return b
    def pad(s,beat,ps,dur,v=.3,a=2.2,r=3.,bright=.5,ch="pad"):
        # warm synth: five slightly detuned voices for each note, slow light and dark
        for p in ps:
            p=mid(p) if isinstance(p,str) else p; s.log.append((ch,beat,p,dur,v)); t0=s.time(beat); d=s.time(beat+dur)-t0; m=int((d+r)*SR); t=np.arange(m)/SR; y=np.zeros((m,2)); f=hz(p); H=int(min(9,3600/f))
            H=max(H,2); lfo=.5+.5*np.sin(TAU*t*s.g.uniform(.05,.11)+s.g.uniform(0,TAU))
            for k in range(5):
                det=(k-2)*3.1+s.g.normal(0,.8); ph0=s.g.uniform(0,TAU); drift=np.sin(TAU*t*s.g.uniform(.09,.22)+s.g.uniform(0,TAU))*2.2; ph=ph0+TAU*np.cumsum(f*2**((det+drift)/1200))/SR; pn=(k-2)/2*.75; z=np.zeros(m)
                for h in range(1,H+1): z+=np.sin(h*ph)*h**-(1.35)*np.exp(-(h-1)*(.95-.45*bright-.25*lfo))
                y+=z[:,None]*np.array([np.cos((pn+1)*np.pi/4),np.sin((pn+1)*np.pi/4)])
            e=env(m,int(min(a,d*.6)*SR),int(r*SR)); s.put(ch,t0-min(.3,t0),y*e[:,None]*v*.055*(200/max(f,110))**.25)
    def glass(s,beat,p,v=.4,ring=4.,ch="glass"):
        p=mid(p) if isinstance(p,str) else p; s.log.append((ch,beat,p,ring,v)); f=hz(p); m=int(ring*1.3*SR); t=np.arange(m)/SR; y=np.zeros((m,2)); 
        for h,a,q in((1,1,1),(2,.32,.55),(3,.12,.35),(4.0,.10*v*2,.18),(6,.05*v*2,.1)):
            if f*h>9000: continue
            for c in(0,1): y[:,c]+=a*np.sin(TAU*f*h*(1+(c-.5)*.0011)*t+s.g.uniform(0,.5))*np.exp(-t/(ring*.26*q*(660/f)**.3))
        at=int(.006*SR); y[:at]*=np.linspace(0,1,at)[:,None]; y[-SR//4:]*=np.linspace(1,0,SR//4)[:,None]; pn=.35*np.sin(p*1.7); s.put(ch,s.when(beat),y*np.array([1-pn,1+pn])*v**1.2*.11)
    def ep(s,beat,p,v=.4,ring=2.6,ch="ep"):
        # soft electric piano: one sine bending another, the bend fades first
        p=mid(p) if isinstance(p,str) else p; v=float(np.clip(v*(1+s.g.normal(0,.08)),.05,1)); s.log.append((ch,beat,p,ring/s.b*.5,v)); f=hz(p); m=int(ring*1.2*SR); t=np.arange(m)/SR; tr=1+.12*np.sin(TAU*4.1*(t+s.time(beat)))[:,None]*np.array([1,-1])
        z=np.sin(TAU*f*t+(2.6*v*np.exp(-t/.6)+.2)*np.sin(TAU*f*t))+.09*v*np.sin(TAU*min(f*7,8000//f*f)*t)*np.exp(-t/.09); z*=np.exp(-t/(ring*.33*(330/f)**.25)); at=int(.004*SR); z[:at]*=np.linspace(0,1,at); z[-SR//5:]*=np.linspace(1,0,SR//5); s.put(ch,s.when(beat),z[:,None]*tr*v**1.2*.12)
    def pluck(s,beat,p,v=.4,ring=1.3,bright=.5,ch="pluck"):
        p=mid(p) if isinstance(p,str) else p; v=float(np.clip(v*(1+s.g.normal(0,.09)),.04,1)); s.log.append((ch,beat,p,ring/s.b*.5,v)); f=hz(p); m=int(ring*SR); t=np.arange(m)/SR; y=np.zeros((m,2))
        for c in(0,1):
            for h in range(1,int(min(10,5000/f))+1): y[:,c]+=np.sin(TAU*f*h*(1+(c-.5)*.002)*t+h*.4)*h**-1.2*np.exp(-t*(2.6+h*(3.4-2.2*bright)))
        at=int(.005*SR); y[:at]*=np.linspace(0,1,at)[:,None]; y[-SR//10:]*=np.linspace(1,0,SR//10)[:,None]; s.put(ch,s.when(beat,.6),y*v**1.2*.1)
    def sub(s,beat,p,dur,v=.4,ch="sub"):
        p=mid(p) if isinstance(p,str) else p; s.log.append((ch,beat,p,dur,v)); t0=s.time(beat); d=s.time(beat+dur)-t0; m=int((d+.8)*SR); t=np.arange(m)/SR; f=hz(p); z=np.sin(TAU*f*t)+.28*np.sin(2*TAU*f*t)+.09*np.sin(3*TAU*f*t); s.put(ch,t0,(z*env(m,int(.09*SR),int(.8*SR)))[:,None]*np.ones(2)*v*.11)
    def real(s,n,beat,p,dur,v=.4,early=None):
        p=mid(p) if isinstance(p,str) else p; s.log.append((n,beat,p,dur,v)); sus=orch.inst(n)[1]; t0=s.time(beat); d=s.time(beat+dur)-t0; y=orch.note(n,p,d,v,.7 if sus else None)
        if y.shape[1]==1: y=np.repeat(y,2,1)
        if sus: k=min(int(.18*SR),len(y)//3); y=y.copy(); y[:k]*=np.sin(np.linspace(0,np.pi/2,k))[:,None]**2
        s.put(n,s.when(beat)-(.09 if sus else 0),y)
SEND=dict(piano=.55,pad=.5,glass=1.1,ep=.6,pluck=.7,sub=.05)
def echo(x,sec,fb=.42,n=5,cut=2600):
    y=np.zeros((len(x)+int(sec*SR*n),2)); z=x; sos=butter(1,cut,"low",fs=SR,output="sos"); so2=butter(1,250,"high",fs=SR,output="sos")
    for k in range(1,n+1): z=sosfilt(so2,sosfilt(sos,z,axis=0),axis=0)*fb; z=z[:,::-1]*np.array([1,.8] if k%2 else [.8,1]); o=int(sec*SR*k); y[o:o+len(z)]+=z
    return y
def mix(s,lev,wet=.5,room=4.2,dark=3600,echoes={},wobble=2.,lufs=-17,fade=3.,lift=.3):
    end=max(t+len(y) for v in s.T.values() for t,y in v)+int(6*SR); dry=np.zeros((end,2)); send=np.zeros((end,2)); M_=pyln.Meter(SR); info={}
    for n,ev in s.T.items():
        b=np.zeros((end,2))
        for t,y in ev: y=y[:end-t]; b[t:t+len(y)]+=y
        if n in orch.PAN and n!="piano": mo=b.mean(1,keepdims=True); th=(orch.PAN[n]+1)*np.pi/4; b=np.concatenate([mo*np.cos(th),mo*np.sin(th)],1)*1.3+(b-mo)*.6
        if n in("violins","violin"): b=sosfilt(butter(1,3000,"low",fs=SR,output="sos"),b,axis=0)
        if n in("piano","cellos","violas","pad"): b=sosfilt(butter(1,45,"high",fs=SR,output="sos"),b,axis=0)
        l=M_.integrated_loudness(b); 
        if np.isfinite(l): b*=10**((-24+lev.get(n,0)-l)/20)   # lev: how loud each player is, against -24
        if n in echoes: q=echo(b,*echoes[n])[:end]; b[:len(q)]+=q
        dry+=b; send+=b*SEND.get(n,.8); info[n]=round(float(l),1)
    ir=hall(room,seed=7,bright=dark); w=np.stack([fftconvolve(send[:,c],ir[:,c])[:end] for c in(0,1)],1); w=sosfilt(butter(1,180,"high",fs=SR,output="sos"),w,axis=0); y=dry*(1-.3*wet)+w*wet
    if wobble: # an old tape: a few hundredths of a semitone, slow
        t=np.arange(end)/SR; d=.0011*wobble*(np.sin(TAU*.31*t)*.6+np.sin(TAU*.83*t+1)*.18+np.sin(TAU*.11*t+2)*.8); a=np.clip((t+.006*wobble+d)*SR,0,end-2); i=a.astype(int); fr=(a-i)[:,None]; y=y[i]*(1-fr)+y[i+1]*fr
    y=sosfilt(butter(2,30,"high",fs=SR,output="sos"),y,axis=0); y=y[:end]
    e=np.abs(y).max(1); pk=e.max(); st=int(np.argmax(e>.004*pk)); q=SR//10; r=np.sqrt((y[:end//q*q].reshape(-1,q,2)**2).mean((1,2))); last=np.where(r>2.2e-3*pk)[0][-1]+1; y=y[max(0,st-int(.03*SR)):min(end,last*q)]
    k=int(.02*SR); y[:k]*=np.linspace(0,1,k)[:,None]; k=int(fade*SR); y[-k:]*=(np.cos(np.linspace(0,np.pi/2,k))**2)[:,None]
    # a slow hand on the fader, so the quiet parts still carry on a phone
    q=SR//10; r=(y[:len(y)//q*q].reshape(-1,q,2)**2).mean((1,2)); w=np.hanning(81); w/=w.sum(); r=np.sqrt(np.convolve(np.pad(r,(40,40),'edge'),w,'valid')); g=(np.maximum(r,r.max()*.1)/r.max())**-lift; y*=np.interp(np.arange(len(y)),np.arange(len(g))*q+q/2,g)[:,None]
    k=int(fade*SR); y[-k:]*=(np.cos(np.linspace(0,np.pi/2,k))**2)[:,None]
    y*=10**((lufs-M_.integrated_loudness(y))/20); e=np.abs(y).max(1); W=882; from numpy.lib.stride_tricks import sliding_window_view as sw
    g=np.minimum(1,.84/np.maximum(sw(np.pad(e,(W,W)),2*W+1).max(1),1e-9)); g=np.convolve(np.pad(g,(W//2,W//2),"edge"),np.ones(W+1)/(W+1),"valid")[:len(y)]; y*=g[:len(y),None]
    return y,dict(limiter=round(20*np.log10(g.min()),1),limited_s=round(float((g<.98).mean()*len(y)/SR),1),sec=round(len(y)/SR,1))
