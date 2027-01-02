# Mélange les enregistrements CC0 en sons de jeu (mono 32 kHz)
import numpy as np, subprocess, wave, os, sys
B=sys.argv[1]; OUT=sys.argv[2]; FM=sys.argv[3]; SR=32000; rng=np.random.default_rng(4); os.makedirs(OUT,exist_ok=True)
def load(f,rate=1.0):
    r=subprocess.run(['ffmpeg','-v','error','-i',f if f.endswith('.flac') else f'{B}/{f}.mp3','-ac','1','-ar',str(SR),'-f','f32le','-'],capture_output=True,check=True).stdout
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
fm=lambda f,lo,hi,r=1:filt(load(f'{FM}/{f}.flac',r),lo,hi)
def cloche(n,pic):  # monte puis redescend en douceur, sans debut net
    x=np.arange(n)/n; return np.where(x<pic,np.sin(np.pi/2*x/pic),np.cos(np.pi/2*(x-pic)/(1-pic)))**2
def souffle(f,lo,hi,dur,pic,r=1):
    a=fm(f,lo,hi,r)[:int(dur*SR)]; return a*cloche(len(a),pic)
for i in range(2):  # aucun gravier ni talon ici : ce sont eux qui crepitaient
    # saut : un souffle leger et le tissu du sweat
    save(f'saut{i+1}',mix(.34,(souffle('swishes-and-zips/swish-soft',250,2400,.3,.35,.85+.08*i),0,.8),(doux(clo(i*2,.95),20),0,.18)),.42,.03,False)
    # retombee : un seul "pouf" rond, amorti
    save(f'chute{i+1}',mix(.3,(doux(fade(fm('impacts/impact-medium-soft',120,650,1.15+.1*i),.07),12),0,1),(doux(fade(filt(load(f'{I}footstep_carpet_00{i}',.9),150,900),.06),12),0,.35)),.5,.02,False)
# glissade : un souffle continu et le tissu qui frotte
c=np.concatenate([clo(0,.75),clo(2,.75)]); 
save('glisse',mix(.6,(souffle('whooshes/whoosh-medium-soft',220,1900,.58,.3),0,.8),(filt(c,300,2200)[:int(.55*SR)]*cloche(len(c[:int(.55*SR)]),.3),0,.22)),.5,.03,False)
t=np.arange(int(.7*SR))/SR  # pièce : tintement de métal (partiels inharmoniques) sur vrais cliquetis
ring=sum(a*np.sin(2*np.pi*f*t)*np.exp(-t/d) for f,a,d in((2950,1,.16),(4710,.6,.12),(5230,.5,.2),(7480,.35,.08),(8900,.2,.05)))
save('piece',mix(.7,(load(f'{R}handleCoins2'),0,.7),(ring/np.abs(ring).max(),.002,.5),(thu(2,1),0,.25)),.85)
