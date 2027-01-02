# Mélange les enregistrements CC0 en sons de jeu (mono 32 kHz)
import numpy as np, subprocess, wave, os, sys
B=sys.argv[1]; OUT=sys.argv[2]; SR=32000; rng=np.random.default_rng(4); os.makedirs(OUT,exist_ok=True)
def load(f,rate=1.0):
    r=subprocess.run(['ffmpeg','-v','error','-i',f'{B}/{f}.mp3','-ac','1','-ar',str(SR),'-f','f32le','-'],capture_output=True,check=True).stdout
    a=np.frombuffer(r,'<f4').astype(float)
    on=np.argmax(np.abs(a)>.04*np.abs(a).max()); a=a[max(0,on-30):]
    if rate!=1: a=np.interp(np.arange(0,len(a)-1,rate),np.arange(len(a)),a)
    return a/np.abs(a).max()
def filt(a,lo=0,hi=1e9,order=4):
    F=np.fft.rfft(a,len(a)*2); f=np.fft.rfftfreq(len(a)*2,1/SR)
    H=1/np.sqrt(1+(f/hi)**order)
    if lo: H=H/np.sqrt(1+(lo/np.maximum(f,1e-3))**order)
    return np.fft.irfft(F*H)[:len(a)]
def fade(a,t): 
    n=len(a); return a*np.exp(-np.arange(n)/SR/t)
def mix(length,*parts):
    o=np.zeros(int(length*SR))
    for a,at,g in parts:
        i=int(at*SR); m=min(len(a),len(o)-i); o[i:i+m]+=a[:m]*g
    return o
# écho léger de la rue, baked
n=int(.35*SR); ir=filt(rng.standard_normal(n)*np.exp(-np.arange(n)/SR/.07),250,3500); ir[:int(.012*SR)]=0; ir/=np.sqrt((ir**2).sum())
def save(name,a,peak=.85,wet=.13,satur=True):
    L=len(a); c=np.fft.irfft(np.fft.rfft(a,2*L)*np.fft.rfft(ir,2*L))[:L]; a=a+c*wet
    if satur: a=np.tanh(a/np.abs(a).max()*1.3)
    a*=peak/np.abs(a).max()
    k=int(.03*SR); a[-k:]*=np.linspace(1,0,k)
    w=wave.open(f'{OUT}/{name}.wav','wb'); w.setparams((1,2,SR,0,'NONE','')); w.writeframes((a*32767).astype('<i2').tobytes()); w.close()
    F=np.abs(np.fft.rfft(a))**2; f=np.fft.rfftfreq(len(a),1/SR)
    e=np.array([np.sqrt((a[i:i+320]**2).mean()) for i in range(0,len(a)-320,320)])
    print(f'{name:8}force {np.sqrt((a**2).mean()):.3f} claquement {np.abs(a).max()/np.sqrt((a[:int(.08*SR)]**2).mean()):.1f} montee {1000*np.argmax(np.abs(a)>.7*np.abs(a).max())/SR:.0f}ms {len(a)/SR:.2f}s grave<200 {F[f<200].sum()/F.sum():.0%} milieu {F[(f>=200)&(f<2000)].sum()/F.sum():.0%} aigu {F[f>=2000].sum()/F.sum():.0%} ',''.join(' .:-=+*#%@'[min(9,int(x/e.max()*9.9))] for x in e))
I='impact-sounds/'; R='rpg-audio/'
con=lambda i,r=1:filt(load(f'{I}footstep_concrete_00{i%5}',r),110,7000)
gra=lambda i,r=1:filt(load(f'{I}footstep_snow_00{i%5}',r),500,9000)
clo=lambda i,r=1:filt(load(f'{R}cloth{i%4+1}',r),400,7000)
thu=lambda i,r=1:filt(load(f'{I}impactSoft_heavy_00{i%5}',r),110,1200)
air=filt(load('opengameart/whoosh-4'),250,2600)
def doux(a,ms):  # attaque arrondie : plus aucun claquement
    k=int(ms/1000*SR); a=a.copy(); a[:k]*=np.sin(np.linspace(0,np.pi/2,k))**2; return a
for i in range(6):  # talon, crissement du gravier, pointe
    r=.94+.03*i
    save(f'pas{i+1}',doux(mix(.3,(con(i,r*.9),0,.75),(fade(gra(i,1.25*r),.09),.004,.5),(con(i+2,r*1.25),.055,.22),(clo(i,1.2),.01,.07)),5),.7)
for i in range(4):  # pas sur les barrières et les toits
    save(f'bois{i+1}',doux(mix(.3,(filt(load(f'{I}footstep_wood_00{i}',.95),190,6000,6),0,.9),(con(i,1.1),0,.45),(clo(i,1.2),.01,.06)),6),.7)
def semelle(i,r):  # pied amorti, sans aigu ni coup de basse
    return doux(filt(load(f'{I}footstep_grass_00{i%5}',r),140,850),9)
e=np.sin(np.linspace(0,np.pi,int(.3*SR)))**1.5
for i in range(2):  # saut : tissu, leger frottement, souffle ; retombee : deux pieds amortis et gravier
    save(f'saut{i+1}',mix(.4,(doux(clo(i*2,.95),12),0,.5),(doux(fade(gra(i+3,1.1),.07),10),0,.3),(air[2000:2000+len(e)]*e,.03,.22)),.5,.04,False)
    save(f'chute{i+1}',mix(.42,(semelle(i,.95),0,.45),(semelle(i+2,1.05),.045,.35),(doux(fade(gra(i,1),.11),14),.004,.5),(doux(clo(i+1,1),15),.02,.3)),.5,.04,False)
g=np.zeros(int(.6*SR))  # glissade : grains de gravier serrés
for k in range(26):
    a=fade(gra(k,1+rng.random()*.6),.05); at=int((k*.019+rng.random()*.01)*SR); m=min(len(a),len(g)-at); g[at:at+m]+=a[:m]*(1-k/30)*(.5+.5*rng.random())
save('glisse',mix(.62,(g,0,.8),(clo(0,.9),0,.25),(con(2,.8),0,.45)),.8)
t=np.arange(int(.7*SR))/SR  # pièce : tintement de métal (partiels inharmoniques) sur vrais cliquetis
ring=sum(a*np.sin(2*np.pi*f*t)*np.exp(-t/d) for f,a,d in((2950,1,.16),(4710,.6,.12),(5230,.5,.2),(7480,.35,.08),(8900,.2,.05)))
save('piece',mix(.7,(load(f'{R}handleCoins2'),0,.7),(ring/np.abs(ring).max(),.002,.5),(thu(2,1),0,.25)),.85)
