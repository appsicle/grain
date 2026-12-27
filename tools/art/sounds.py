import numpy as np,wave
R=44100;rng=np.random.default_rng(3);O='./'
def t(d):return np.arange(int(R*d))/R
def env(x,a,k):return np.minimum(1,x/a)*np.exp(-x*k)
def lp(x,f):
    a=np.exp(-2*np.pi*np.asarray(f)/R)*np.ones(len(x));y=np.zeros(len(x));s=0.
    for i in range(len(x)):s=a[i]*s+(1-a[i])*x[i];y[i]=s
    return y
def glass(d,f,parts,k,a=.0008):
    x=t(d);return sum(g*np.sin(2*np.pi*f*r*x+p)*np.exp(-x*k*q) for r,g,q,p in parts)*np.minimum(1,x/a)
P=[(1,1,1,0),(2.76,.45,1.7,.4),(5.4,.22,2.8,1.1),(8.9,.10,4.5,.3)]
def rev(y,w=.25,d=.5):
    n=int(R*d);z=np.concatenate([y,np.zeros(n)]);o=z.copy()
    for ms,g in((23,.5),(37,.42),(53,.34),(79,.27),(113,.2),(151,.14)):
        k=int(R*ms/1000);o[k:]+=w*g*z[:-k]
    return o
def save(n,y,v=.8,pan=None):
    y=y/np.abs(y).max()*v;f=np.minimum(1,np.arange(len(y))[::-1]/(R*.01));y=y*f;s=np.stack([y,y],1)
    if pan is not None:l=np.linspace(*pan,len(y));s=np.stack([y*np.cos((l+1)*np.pi/4),y*np.sin((l+1)*np.pi/4)],1)*1.2
    w=wave.open(O+n+'.wav','wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(R);w.writeframes((np.clip(s,-1,1)*32767).astype('<i2').tobytes())
def thock(d,f,k):x=t(d);return np.sin(2*np.pi*(f*x+f*.5*(1-np.exp(-x*90))/90))*np.exp(-x*k)
noise=lambda d:rng.standard_normal(int(R*d))
save('click',rev(thock(.12,210,60)*.9+np.pad(glass(.10,2350,P,75),(0,int(R*.12)-int(R*.10)))*.45+env(t(.12),.0003,420)*noise(.12)*.25,.12,.12))
save('tick',env(t(.035),.0002,300)*noise(.035)*.35+glass(.035,3900,P,190)*.6+thock(.035,420,170)*.5,.55)
def whoosh(d,f0,f1,shape):
    x=t(d);u=x/d;f=f0*(f1/f0)**u;b=lp(noise(d),f);b=b-lp(b,f*.35);tone=np.sin(2*np.pi*np.cumsum(f*.32)/R)*.05+np.sin(2*np.pi*np.cumsum(f*.48)/R)*.03
    e=np.sin(np.pi*u**shape)**1.6;return (b/np.abs(b).max()*.8+tone)*e
save('zoomin',rev(whoosh(.42,320,3400,.62),.2,.2),.5);save('zoomout',rev(whoosh(.40,3000,260,.9),.2,.2),.45)
def seq(notes,gap,k=7,d=1.):
    y=np.zeros(int(R*(d+gap*len(notes))))
    for i,(f,g) in enumerate(notes):q=glass(d,f,P,k);o=int(R*gap*i);y[o:o+len(q)]+=q*g
    return y
save('open',rev(seq([(587.33,.7),(880,.8),(1318.5,.6)],.045,6,.9)+np.pad(whoosh(.3,400,2600,.7)*.5,(0,int(R*(.9+.135))-int(R*.3))),.3,.7),.55)
save('close',rev(seq([(1174.7,.6),(739.99,.7)],.05,11,.5),.25,.4),.42)
x=t(.22);save('drop',rev(np.sin(2*np.pi*np.cumsum(620+900*np.exp(-x*26)*(-1)+1500*x*2.2)/R)*env(x,.002,24),.3,.3),.42)
save('match',rev(seq([(783.99,.5),(987.77,.55),(1174.7,.6),(1567.98,.5)],.055,7,.8),.35,.8),.42)
save('key',thock(.05,330,130)*.6+env(t(.05),.0002,500)*noise(.05)*.3+glass(.05,2900,P,160)*.25,.35)
save('keep',rev(seq([(880,.7),(1318.5,.7)],.06,9,.6),.25,.4),.45);save('toss',rev(whoosh(.24,1900,240,.45)+np.pad(thock(.12,120,38),(int(R*.09),int(R*.24)-int(R*.12)-int(R*.09)))*.8,.15,.15),.5)
save('done',rev(seq([(587.33,.6),(739.99,.6),(880,.7),(1174.7,.7),(1760,.4)],.075,4.5,1.4),.4,1.1),.5)
