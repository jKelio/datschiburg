"""Bereitet die CC0-Figur von Quaternius vor: schreibt die Ruhepose in die UVs, damit der Shader Kleidung und Gesicht
daraufmalen kann, und erzeugt Frisuren. Aufruf: python figur_vorbereiten.py UAL1_Standard.glb ../assets/figur"""
import json, struct, sys, math
import numpy as np
from geo import *
quelle,ziel=sys.argv[1:3]
b=bytearray(open(quelle,'rb').read()); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); bo=20+n+8
def ort(i): a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; assert a['componentType']==5126 and 'byteStride' not in v; return bo+v.get('byteOffset',0)+a.get('byteOffset',0),a['count']
for p in j['meshes'][0]['primitives']:
    at=p['attributes']; o,c=ort(at['POSITION']); v=np.frombuffer(b,np.float32,c*3,o).reshape(-1,3).copy()
    o,c2=ort(at['TEXCOORD_0']); b[o:o+c*8]=np.stack([v[:,2],np.full(c,float(p['material']))],1).astype(np.float32).tobytes()
    o,c2=ort(at['TEXCOORD_1']); b[o:o+c*8]=v[:,:2].astype(np.float32).tobytes()
open(ziel+'/figur.glb','wb').write(b)
# Frisuren im Koordinatensystem der Ruhepose (x links/rechts, y hoch, z vorne); geo.py nutzt z hoch -> (x,-z,y)
MX,MY,MZ=0.,1.712,.004; RX,RY,RZ=.093,.124,.121
def kappe(rand,dick,rausch=0.,nu=22,nv=12,seed=1,farbe='#FFFFFF',lang=None):
    m=Netz(); rng=np.random.default_rng(seed); w=rng.normal(0,rausch,(nu,nv+1)); w[:,::2]*=.4; fr=rng.normal(0,.085 if rausch else 0,nu); fr[::2]+=.10 if rausch else 0
    def pt(i,k,f):
        a=2*math.pi*(i%nu)/nu; t0=rand(a)+fr[i%nu]*(.4+.6*max(0,math.cos(a))); t=t0*k/nv; r=1+(dick*(1-(.55 if k==nv else 0))+w[i%nu,k]*(k>0))*f
        x,y,z=math.sin(t)*math.sin(a),math.cos(t),math.sin(t)*math.cos(a); y_=MY+RY*r*y; q=1.
        if lang and k>nv*.55: s=(k-nv*.55)/(nv*.45); back=max(0,.35-math.cos(a)); y_-=lang*s**1.3*min(1,back*1.4); q=1+.10*s*min(1,back)
        return (MX+RX*r*x*q,-(MZ+RZ*r*z*q),y_)
    for i in range(nu):
        for k in range(nv):
            P=[pt(i,k+1,1),pt(i+1,k+1,1),pt(i+1,k,1),pt(i,k,1)]; m.flaeche(P if k else P[:3],farbe); 
        m.flaeche([pt(i+1,nv,1),pt(i,nv,1),pt(i,nv,-.9),pt(i+1,nv,-.9)],farbe)
    return m
vorn=lambda a:.5+.5*math.cos(a)
kurz=lambda a:math.radians(118-62*vorn(a)**.75-8*math.exp(-((abs(math.pi-abs(math.pi-a))-1.55)/.28)**2))
F={}
F['kurz']=kappe(kurz,.17,.06,seed=3)
t=kappe(lambda a:math.radians(116-54*vorn(a)**.8),.15,.05,seed=5); 
for k in range(6): kugel(t,-.05+.02*k,-.095+.004*abs(k-2.5),1.832+.006*math.sin(k*2),.026,'#FFFFFF',6,4)
F['tolle']=t
F['lang']=kappe(lambda a:math.radians(122-60*vorn(a)**.7),.17,.05,seed=7,lang=.20)
d=kappe(lambda a:math.radians(112-55*vorn(a)**.75),.12,.035,seed=9); kugel(d,0,.115,1.805,.052,'#FFFFFF',9,6); F['dutt']=d
z=kappe(lambda a:math.radians(114-56*vorn(a)**.75),.13,.045,seed=11); drehkoerper(z,0,.150,[(0,1.60),(.022,1.63),(.034,1.70),(.03,1.76),(.0,1.79)],7,'#FFFFFF'); F['zopf']=z
c=kappe(lambda a:math.radians(84),.12,0,nv=8,farbe='#FFFFFF'); 
for i in range(8):
    a0,a1=math.radians(-62+15.5*i),math.radians(-62+15.5*(i+1)); q=lambda a,r,h:(RX*1.13*r*math.sin(a),-(MZ+RZ*1.13*(1 if r==1 else 1)*math.cos(a)+(.075*math.cos(a)**.5 if r>1 else 0)),h)
    A,B,C,D=q(a0,1,1.735),q(a1,1,1.735),q(a1,1.02,1.722),q(a0,1.02,1.722); c.flaeche([D,C,B,A],'#E8E8E8'); c.flaeche([A,B,C,D],'#C8C8C8')
F['cap']=c
mu=kappe(lambda a:math.radians(92-10*vorn(a)),.17,.0,nv=9); kugel(mu,0,-.004,1.873,.026,'#FFFFFF',7,5); F['muetze']=mu
# Kapuze im Nacken fuer Hoodies
k=Netz()
for i in range(12):
    f=lambda i,w:(lambda a:((.098+.036*math.cos(w))*math.sin(a),(.075+.036*math.cos(w))*(-math.cos(a))+.055,1.497+.040*math.sin(w)-.022*math.cos(a)))(math.pi*(.12+.80*2*i/12+.10*1) if False else 2*math.pi*i/12)
    for q in range(6): a,b_=2*math.pi*q/6,2*math.pi*(q+1)/6; k.flaeche([f(i,a),f(i+1,a),f(i+1,b_),f(i,b_)],'#FFFFFF')
F['kapuze']=k
print('Frisuren',schreibe_glb(ziel+'/frisuren.glb',{n:{'Haar':m} for n,m in F.items()}))
