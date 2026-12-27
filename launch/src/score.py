"""Contact, original score for the Grain trailer. 24 bars, 150 bpm, 30fps."""
import numpy as np
import soundfile as sf
from scipy.signal import butter,sosfilt
R=48000
B=0.4
rng=np.random.default_rng(5672)
length=96
out=np.zeros((round(R*B*length),2))
def tt(s):return np.arange(round(s*R))/R
def hz(n):return 440*2**((n-69)/12)
tau=np.pi*2
def sin(t):return np.sin(t*tau)
def noise(t):return rng.standard_normal(len(t))
def filt(x,f,k='lowpass',n=2):return sosfilt(butter(n,f,btype=k,fs=R,output='sos'),x)
def env(t,a,d):return (1-np.exp(-t/a))*np.exp(-t/d)
def drop(b,s,g=1,p=0,echo=0):
 s=np.asarray(s)
 fade=min(360,len(s)//5)
 s[-fade:]*=np.linspace(1,0,fade)
 for e in range(4 if echo else 1):
  q=p if e==0 else (-1)**e*.75
  i=round(R*B*(b+e*.75)); j=min(i+len(s),len(out))
  if i<0 or j<=i:continue
  out[i:j]+=s[:j-i,None]*np.sqrt(np.array([1-q,1+q]))*(g*echo**e)
def kick(b,v=1):
 t=tt(.34)
 x=sin(48*t+2.74*(1-np.exp(-t*32))+1.19*(1-np.exp(-t*147))) * np.exp(-t*10)
 body=np.tanh(2.25*x)*np.exp(-t*2.5)
 click=filt(noise(t),7000,'highpass')*np.exp(-t*310)
 drop(b,body+.3*click,.92*v)
def snare(b,v=1):
 t=tt(.265);x=noise(t)
 zap=sin(178*t+1.42*(1-np.exp(-t*55)))*np.exp(-t*29)
 burst=filt(x,[1100,11700],'bandpass')
 clap=sum(np.where(t>d,np.exp(-(t-d)*310),0) for d in [0,.008,.015,.026])
 drop(b,np.tanh(1.5*zap+1.2*burst*(.62*np.exp(-t*17)+.52*clap)),v*.59)
 for p in [-.75,.75]:drop(b,filt(noise(t),3900,'highpass')*env(t,.014,.059),v*.11,p)
def hat(b,v,decay=.018,p=0):
 t=tt(.01+decay*5)
 x=noise(t)+.24*sum(np.sign(sin(f*t)) for f in [2821,3602,4019,5318,7002])
 drop(b,filt(x,[7400,16300],'bandpass')*env(t,.0005,decay),v*.25,p)
def snap(b,v=1):
 t=tt(.14)
 drop(b,np.tanh(filt(noise(t),[1300,5800],'bandpass')*(np.exp(-t*160)+np.exp(-abs(t-.039)*225)) +.48*sin(1540*t)*np.exp(-t*250)),.58*v,.21,.12)
def swell(b,d,vol=1,reverse=False):
 t=tt(d*B); k=t/t[-1]
 for p in [-.87,.87]:
  z=filt(noise(t),[390,10800],'bandpass')
  y=(z*.7+.23*sin(62*t+2100*t*k**3)+.23*sin(100*t+800*t*k**2))*k**3
  if reverse:y=y[::-1]
  drop(b,y,.29*vol,p)
def crash(b,v=1):
 for p in [-.5,.5]:
  t=tt(1.4);z=filt(noise(t),[5500,14500],'bandpass')
  drop(b,z*env(t,.002,.34),.2*v,p)
 t=tt(.93)
 drop(b,sin(36*t+1.3*(1-np.exp(-t*9)))*env(t,.006,.31),.55*v)
def side(b,t):
 return .16+.84*np.clip(((b+t/B)%1)*3,0,1)**1.5
def bass(b,n,d,mode,gain=1):
 t=tt(d*B)
 wobble=mode%3
 phase=hz(n)*t+.13*(1-np.exp(-180*t))
 mod=sin(phase*(1 if wobble==0 else 2)+.13*sin(phase*3))
 reese=np.tanh(2.65*(sin(phase*2+.35*mod*env(t,.004,.14))+.47*sin(phase*2.013)+.31*sin(phase*3.991)))
 body=filt(reese,510+350*wobble)
 shape=np.minimum(1,t/.004)*np.minimum(1,(t[-1]-t)/.03)*side(b,t)
 drop(b,(.66*sin(phase)+.38*body+.1*sin(phase*3))*shape,.85*gain)
def saw(phase):return 2*(phase-np.floor(phase+.5))
def stack(b,notes,d,v=1):
 t=tt(B*d)
 for p,r in [(-.83,.996),(.83,1.004)]:
  z=sum(saw(t*hz(n)*r+0.062*i)+.44*saw(t*hz(n)*2*r) for i,n in enumerate(notes))
  z=filt(z,3200)
  z=(z*.62+filt(z,890))
  drop(b,np.tanh(z*.59)*env(t,.005,d*.193)*side(b,t),.23*v,p,.21)
def ping(b,n,v=1,ratio=1,spread=0):
 t=tt(.36);ph=hz(n)*t
 core=sin(ph+.43*sin(ph*(2.003+ratio))*np.exp(-t*24))+.48*sin(ph*2.01)+.2*sin(ph*3)
 sig=filt(np.tanh(1.65*core),5400)*env(t,.0015,.066)
 drop(b,sig,.27*v,spread,.31)
def rip(b,n,d,ratio,g=1):
 t=tt(B*d);f=hz(n)
 ph=f*t*(1+ratio*t/t[-1]*.5)
 osc=saw(ph)*.72+saw(ph*.993)*.41+saw(ph*1.009)*.4+.23*sin(ph*3+.42*sin(ph*2))
 drop(b,np.tanh(filt(osc,3600)*1.7)*env(t,.004,.14)*side(b,t),.33*g,0,.26)

# Short changing FM figures and syncopated octave answers. Breaks swap a
# four-on-the-floor kick for an offbeat kick and ghost snare.
voicing=[[53,60,65,68,75],[49,56,63,68,72],[56,60,67,70,75],[51,58,62,65,72]]
root=[29,25,32,27]
for bar in range(24):
 b=bar*4; j=([0,0,1,3,0,1,2,3,0,1,0,3,1,2,0,3,0,0,1,3,0,1,3,0])[bar]
 chord=voicing[j]; n=root[j]
 # punctuated stop before the drops
 ending=bar in [3,7,11,15,19,21]
 brk=bar in [8,9,10,11,12,13,14,15]
 stop=bar in [0,1,3,15,22,23]
 if bar in [0,1]:
  kicks=[[0,1.5,2.75],[0,.75,2,2.75,3.5]][bar]
 elif bar==23:kicks=[0]
 elif bar==22:kicks=[0,.75,1.5,2.5,3]
 elif bar in [3,15]:kicks=[0,1,2,2.5]
 elif brk:kicks=[0,1.75,2.5,3.5] if bar%2 else [0,.75,2.5,3.75]
 else:kicks=[0,1,2,3]+([3.5] if bar%4==2 else [])
 for k in kicks:kick(b+k,.77 if k%1 else 1)
 if bar<23:
  for k in ([1,3] if not stop else [1,2.5]):snare(b+k,.91)
  if brk:snare(b+2.25,.32);snare(b+3.375,.25)
  for i in range(16):
   if i%4==0 and not brk or (bar in [3,15] and i>12):continue
   if bar<2 and i%2==1:continue
   hat(b+i/4+(.021 if i%2 else 0), (.85 if i%4==2 else rng.uniform(.2,.55)), (.065 if i%4==2 else .014),.46*(-1)**(i%3))
  if ending:
   for i in range(6):
    snare(b+3+i/8,.17+.073*i)
    hat(b+3+i/8,.53,.012,.65*(-1)**i)
 if bar in [0,1,3,15,23]:
  stack(b,chord,3.75,1.02);bass(b,n,1.8,bar,.84)
  if bar!=23:
   for i in range(7):ping(b+.5*i,chord[[1,3,4,2,3,1,2][i]]+12,.78,2,.56*(-1)**i)
  continue
 pattern=[(0,.65,0),(.75,.22,12),(1.25,.46,0),(1.75,.21,7),(2,.46,0),(2.5,.47,0),(3.25,.21,12),(3.5,.44,0)]
 if brk:pattern=[(0,1.4,0),(1.5,.23,12),(1.75,.62,0),(2.5,.64,0),(3.25,.25,7),(3.5,.46,0)]
 if bar%3==2:pattern=[(0,.68,0),(.75,.45,0),(1.25,.24,12),(1.5,.48,0),(2,.72,0),(2.75,.47,7),(3.25,.45,0)]
 for i,(k,d,r) in enumerate(pattern):
  if ending and k>=3.25:continue
  bass(b+k,n+r,d,i,.8 if r else 1)
 for k,d in ([(0,1.4),(1.75,.52),(2.5,1.4)] if brk else [(0,1.1),(.75,.31),(1.5,.45),(2.5,.81),(3.5,.41)]):
  stack(b+k,chord,d,.95 if k%1 else 1.12)
 riff=[[2,4,1,3,4,2],[1,3,4,3,1,2],[3,1,2,4,3,1],[4,3,2,4,1,3]][bar%4]
 for i,k in enumerate([.25,.75,1.5,2.25,2.75,3.5]):
  if ending and k>3:continue
  if bar%4==2 and i in (1,3):continue
  note=chord[riff[i]]+12
  if bar>=16 and i%2==1:rip(b+k,note-12,.48,-.04,.97)
  else:ping(b+k,note,.74 if bar<16 else .9,bar%3,(-1)**i*.5)
 if bar in [4,6,12,14,16,18,20]:
  rip(b,n+24,.72,-.48,1.3);rip(b+1.75,n+36,.38,-.23,.94)
for b in [0,4,8,16,24,32,40,48,56,64,72,80,88,92]:crash(b,.72 if b%16 else 1)
for b in [4,8,16,24,32,40,48,56,64,72,80,88,92]:
 swell(b-(2 if b%16 else 3),(2 if b%16 else 3),.84);swell(b,.67,.62,True)
for b in [0,1,1.5,2,3,4,5,6,9,10,11,12,16,18,20,22,24,25.5,26,27,28,28.5,29,29.5,30,31,32,35,36,36.5,37,37.5,38,40,44,48,50,52,54,56,58,60,62,64,67,69,71,72,76,78,80,82,84,85,86,87,88,89,90,91,92]:snap(b,.94)
for i,n in enumerate([77,84,80,87,89]):ping(91.25+i*.1875,n,1.04,1,.26*(-1)**i)
stack(92,[53,60,67,68,75],4,1)
for k in range(2):
 out[:,k]=filt(out[:,k],27,'highpass')
out=np.tanh(out*1.25)*.87
out[-40000:]*=np.linspace(1,0,40000)[:,None]**1.35
out[:160]*=np.linspace(0,1,160)[:,None]
print('seconds',len(out)/R, 'rms',20*np.log10(np.mean(out**2)**.5))
sf.write('film/Contact.wav',out,R,subtype='PCM_24')
