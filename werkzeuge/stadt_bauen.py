"""Baut aus den Umrissen (umrisse.json) die Haeuser: Fassaden, Daecher, Gauben, Kamine -> assets/stadt/stadt.glb"""
import json, math, sys, random
import numpy as np, shapely
from shapely.geometry import Polygon, MultiLineString, LineString, Point, box, shape
from shapely.ops import split, unary_union
from shapely.strtree import STRtree
from shapely import affinity
from geo import *
ein,aus=sys.argv[1],sys.argv[2]; rnd=random.Random(1985)
roh=json.load(open(ein+'/umrisse.json')); det=json.load(open(ein+'/details.json'))
tram=LineString(det['tram'])
WAHRZEICHEN={'rathaus':box(33,-46,68,0),'perlach':box(19.5,12,51,37),'dom':box(-150,400,-60,440),'ulrich':box(125,-840,195,-805),'ulrich_ev':box(148,-796,166,-774)}
haus=[]
for o in roh:
    g=Polygon(o['p'],o['h']).buffer(0)
    if g.geom_type!='Polygon': g=max(g.geoms,key=lambda q:q.area)
    if any(g.intersection(w).area>.3*g.area or g.contains(w.centroid) for w in WAHRZEICHEN.values()): continue
    haus.append([o['k'],g])
def kanten(g):
    c=list(shapely.geometry.polygon.orient(g).exterior.coords); return [(c[i],c[i+1]) for i in range(len(c)-1)]
# verschmolzene Zeilen in altstadttypische Parzellen teilen
neu=[]
for k,g in haus:
    if k=='haus' and 430<g.area<2600 and g.distance(tram)<130:
        a,b=max(kanten(g),key=lambda e:math.dist(*e)-.35*min(LineString(e).distance(tram),60)); d=np.array(b)-np.array(a); L=np.linalg.norm(d); d/=L; q=np.array([-d[1],d[0]])
        t=[np.dot(p,d) for p in g.exterior.coords]; pos=min(t)+rnd.uniform(10,15); teile=[g]
        while pos<max(t)-7:
            l=LineString([d*pos+q*(np.dot(a,q)-300),d*pos+q*(np.dot(a,q)+300)]); teile=[x for s in teile for x in split(s,l).geoms]; pos+=rnd.uniform(10,16)
        neu+=[[k,x] for x in teile if x.area>18]
    else: neu.append([k,g])
haus=[[k,x.buffer(-.02,join_style=2)] for k,g in neu for x in ([g] if g.geom_type=='Polygon' else g.geoms)]
haus=[h for h in haus if h[1].geom_type=='Polygon' and h[1].area>14]
baum=STRtree([g for _,g in haus]); G=[g for _,g in haus]
FAS=['#F1E3C2','#E9C98B','#EBC0A0','#E8C4B8','#CDD6B4','#C3CCD2','#F3EFE6','#DCCBA6','#E2A96B','#D6BFA8','#F0DDB0','#D3C3D6','#E7D6C9','#F5E9CF']
DACH=['#C4532F','#B84C2C','#A9472F','#CB5F38','#B25436','#9E4A35']
# Rathausplatz nach Fotos: (Punkt im Haus) -> Farbe, Geschosse, Dachfarbe, Stil, Flachdach
FEST=[((-8,42),'#D8CDB4',3,'#6E4B3C',2,0),((-8,54),'#E6D3AC',4,'#8E4A36',2,0),((-25,-52),'#DCCFB4',4,'#9E4A35',4,0),((-25,-74),'#DCCFB4',4,'#9E4A35',1,0),((24,66),'#C99E86',5,'#8A8F94',3,1),((36,66),'#C99E86',5,'#8A8F94',3,1),
((-70,-2),'#BDB9D6',4,'#A9472F',2,0),((-75,-12),'#E6BE6A',4,'#B84C2C',2,0),((-80,-25),'#E6BE6A',4,'#B84C2C',2,0),((-76,-52),'#EBD3A2',4,'#B84C2C',2,0),((-66,16),'#E5A556',4,'#A9472F',2,0),((-72,12),'#C2573C',3,'#9E4A35',1,0),
((-54,30),'#F1E3C2',4,'#C4532F',2,0),((-62,34),'#CDD6B4',4,'#B25436',2,0),((-46,42),'#EBC0A0',4,'#B84C2C',2,0),((-50,70),'#F3EFE6',4,'#A9472F',2,0),((48,-58),'#E3BFB2',5,'#8A8F94',3,1),((50,-75),'#E9C98B',4,'#B84C2C',2,0),((66,47),'#CDBFA2',4,'#9E4A35',2,0),((40,42),'#D9CBB0',4,'#A9472F',2,0),((26,-152),'#D9A35E',4,'#B84C2C',2,0)]
Z=90.; zellen={}
def zelle(p,name):
    k='Block_%d_%d'%(math.floor(p[0]/Z),math.floor(p[1]/Z)); return zellen.setdefault(k,{}).setdefault(name,Netz())
def tri(poly):
    r=[]
    for t in shapely.constrained_delaunay_triangles(poly).geoms:
        c=list(shapely.geometry.polygon.orient(t).exterior.coords)[:3]; r.append(c)
    return r
stat=dict(haus=0,gauben=0)
def baue(k,g,farbe,geschosse,dachf,stil,flach,nachbarn=True,i=-1,detail=True):
    c=g.representative_point(); fa=zelle((c.x,c.y),'Fassade'); da=zelle((c.x,c.y),'Dach'); st=zelle((c.x,c.y),'Stein')
    eg=4.3 if stil in(2,4) else 3.5; H=eg+geschosse*3.25+.35; fcol=hexrgb(farbe); dcol=hexrgb(dachf)
    frei=[]; fest=[]
    for aussen,ring in [(True,g.exterior),*((False,r) for r in g.interiors)]:
        r=list(ring.coords)
        if aussen!=ring.is_ccw: r=r[::-1]
        for a,b in zip(r[:-1],r[1:]):
            L=math.dist(a,b)
            if L<.05: continue
            nx,ny=(b[1]-a[1])/L,-(b[0]-a[0])/L; n=0
            if nachbarn:
                for t in (.2,.5,.8):
                    q=Point(a[0]+(b[0]-a[0])*t+nx*.7,a[1]+(b[1]-a[1])*t+ny*.7)
                    if any(j!=i and G[j].contains(q) for j in baum.query(q)): n+=1
            (fest if n>=2 else frei).append((a,b,L))
            s=0 if n>=2 or L<1.6 else stil
            if s in(2,4) and LineString([a,b]).distance(tram)>95 and rnd.random()<.6: s=1
            fa.flaeche([(*a,0),(*b,0),(*b,H),(*a,H)],fcol,uv=[(0,0),(L,0),(L,H),(0,H)],uv2=(L,H),a=(s*16+8)/255)
    if not frei: frei=fest; fest=[]
    ml=MultiLineString([[a,b] for a,b,_ in frei])
    if flach:
        for t in tri(g): da.flaeche([(*p,H) for p in t],dcol)
        for a,b,L in frei+fest: 
            R=Rahmen((*a,H),(b[0]-a[0],b[1]-a[1])); quader(st,R,0,L,-.25,.12,-.3,.55,'#D9D5CC')
        if g.area>220 and detail:
            q=affinity.scale(g.minimum_rotated_rectangle,.32,.32); e=list(q.exterior.coords); R=Rahmen((*e[0],H),(e[1][0]-e[0][0],e[1][1]-e[0][1])); 
            quader(st,R,0,math.dist(e[0],e[1]),-math.dist(e[1],e[2]) if not q.exterior.is_ccw else 0,0 if not q.exterior.is_ccw else math.dist(e[1],e[2]),0,2.6,'#A9ABAC')
    else:
        Q=lambda d:g.difference(ml.buffer(d,cap_style='square',join_style='mitre',mitre_limit=3)) if d>0 else g
        lo,hi=0.,30.
        for _ in range(14):
            mi=(lo+hi)/2; lo,hi=(mi,hi) if Q(mi).area>.4 else (lo,mi)
        cap=8.2 if k!='gross' else 11.; nei=math.tan(math.radians(48)); hoch=min(cap,lo*nei); nei=max(hoch/max(lo,.1),math.tan(math.radians(33))); dm=min(lo,hoch/nei)
        z=lambda P:H+np.minimum(shapely.distance(shapely.points(np.asarray(P)[:,:2]),ml)*nei,hoch)
        stufen=[Q(dm*f) for f in (0,.33,.66,.985)]
        for s0,s1 in zip(stufen,stufen[1:]+[None]):
            ring=s0 if s1 is None else s0.difference(s1)
            for t in getattr(ring,'geoms',[ring]):
                if t.geom_type!='Polygon' or t.area<.02: continue
                for c3 in tri(t):
                    zz=z(c3); da.flaeche([(p[0],p[1],float(h)) for p,h in zip(c3,zz)],dcol)
        for a,b,L in fest:
            m=max(2,int(L/1.2)+1); ts=np.linspace(0,1,m+1); P=np.array([[a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t] for t in ts]); zz=z(P)
            for j in range(m):
                if max(zz[j],zz[j+1])>H+.05: fa.flaeche([(*P[j],H),(*P[j+1],H),(*P[j+1],zz[j+1]),(*P[j],zz[j])],fcol,uv2=(L,H),a=8/255)
        for a,b,L in frei:
            R=Rahmen((*a,H),(b[0]-a[0],b[1]-a[1])); quader(st,R,-.1,L+.1,-.1,.42,-.32,.1,'#EDE6D6',boden=True)
            if detail and L>6 and hoch>4 and rnd.random()<.62:
                n=int((L-1.5)/3.7); off=(L-(n-1)*3.7)/2 if n else 0
                for j in range(n):
                    u=off+j*3.7
                    if rnd.random()<.25: continue
                    d0=1.0; z0=d0*nei; h=1.55; d1=(z0+h+.25)/nei
                    if Q(d1).area<1: continue
                    quader(fa,R,u-.75,u+.75,-d1,-d0,z0-.2,z0+h,fcol,a=8/255); tafel(st,R,u-.5,u+.5,z0+.35,z0+h-.12,-d0+.03,'#2F3E4E'); 
                    da.flaeche([R.p(u-.95,-d0+.25,z0+h),R.p(u+.95,-d0+.25,z0+h),R.p(u+.95,-d1-.35,z0+h+.45),R.p(u-.95,-d1-.35,z0+h+.45)],dcol); stat['gauben']+=1
        if detail:
            for _ in range(1+int(g.area>180)):
                q=Q(dm*.7); q=max(getattr(q,'geoms',[q]),key=lambda x:x.area)
                if q.is_empty: break
                p=q.representative_point() if _==0 else q.centroid; zz=float(z([(p.x,p.y)])[0]); R=Rahmen((p.x,p.y,0),(1,0)); quader(st,R,-.4,.4,-.4,.4,zz-1.2,zz+1.5,'#A8674E')
    stat['haus']+=1
    return H
karte=[]
for i,(k,g) in enumerate(haus):
    if g.buffer(-1.1).is_empty: continue
    dt=g.distance(tram); A=g.area; c=g.representative_point()
    if dt<28: n=rnd.choice([3,4,4,4])
    elif A<110: n=rnd.choice([1,2,2,3])
    else: n=rnd.choice([2,3,3,4])
    farbe=rnd.choice(FAS); dachf=rnd.choice(DACH); stil=2 if dt<42 else rnd.choice([1,1,2]); flach=0
    if k in('denkmal','museum'): stil=1; farbe=rnd.choice(['#F1E3C2','#EFD9A8','#F3EFE6','#E9C98B'])
    if k=='gross': n=3; stil=5; farbe='#F3EDDD'
    if (k=='haus' and A>1100) or (k=='haus' and A>380 and rnd.random()<.22): stil=3; flach=1; dachf='#8A8F94'; farbe=rnd.choice(['#D9D3C7','#C9CDD0','#D8C2AC','#E4DED2'])
    if k=='schule': stil=3; farbe='#E5CF9E'
    for p,*w in FEST:
        if g.contains(Point(p)): farbe,n,dachf,stil,flach=w
    baue(k,g,farbe,n,dachf,stil,flach,i=i); karte.append([[round(a,1),round(b,1)] for a,b in g.exterior.coords[:-1]])
# Kulisse ausserhalb der Kartendaten
import cv2
f=cv2.imread(ein+'/gebiet.png',0); X0,Y1=-195,592; f=cv2.dilate(f,np.ones((27,27)))
innen=lambda x,y:0<=int(Y1-y)<f.shape[0] and 0<=int(x-X0)<f.shape[1] and f[int(Y1-y),int(x-X0)]>0
kul=0; y=-1160.
while y<780:
    x=-440.
    while x<560:
        px,py=x+rnd.uniform(-3,3),y+rnd.uniform(-3,3); w=rnd.uniform(5.5,9.5); t=rnd.uniform(5,6.5)
        if not innen(px,py) and not innen(px+w,py) and not innen(px-w,py) and rnd.random()<.86:
            baue('kulisse',affinity.rotate(box(px-w,py-t,px+w,py+t),rnd.choice([4,-86])+rnd.uniform(-9,9)),rnd.choice(FAS),rnd.choice([2,2,3]),rnd.choice(DACH),1,0,nachbarn=False,detail=False); kul+=1
        x+=24.5
    y+=20.5
# Parkplaetze entlang der Maximilianstrasse
B2=STRtree(G); B3=[Point(p) for p in det['baeume']]; park=[]; sk=0.; seite=1
while sk<tram.length:
    p,q=tram.interpolate(sk),tram.interpolate(sk+1); d=np.array([q.x-p.x,q.y-p.y]); d/=np.linalg.norm(d); sk+=19; seite=-seite
    if not(-770<p.y<-255): continue
    for off in(8.2,7.2,9.4,6.4):
        c=np.array([p.x,p.y])+seite*(off+(3.1 if seite>0 else 0))*np.array([-d[1],d[0]]); w=math.degrees(math.atan2(d[1],d[0]))
        r=affinity.rotate(affinity.translate(box(-2.4,-1.15,2.4,1.15),*c),w)
        if all(G[j].distance(r)>.9 for j in B2.query(r.buffer(1.5))) and all(b.distance(r)>1.3 for b in B3) and Point(114.1,-433.5).distance(r)>8:
            park.append([round(float(c[0]),1),round(float(c[1]),1),round(w-90+(180 if rnd.random()<.5 else 0),1)]); break
print('Parkplaetze',len(park))
json.dump({'parkplaetze':park,'haeuser':karte,'baeume':det['baeume'],'laternen':det['laternen'],'tram':det['tram'],'auslassen':[list(map(list,w.exterior.coords[:-1])) for w in WAHRZEICHEN.values()],'ursprung':{'lat':48.36895,'lon':10.898}},open(aus+'/stadt.json','w'),separators=(',',':'))
# Minikarte, 0.5 m je Pixel
sd=cv2.imread(aus+'/boden_sdf.png',cv2.IMREAD_UNCHANGED).astype(float); mk=np.full((*sd.shape[:2],3),(196,206,212),np.uint8)
mk[sd[:,:,1]>127]=(222,232,238); mk[sd[:,:,0]>127]=(160,205,150); mk[sd[:,:,2]>127]=(255,255,255); mk[(sd[:,:,3]<34)]=(90,90,90)
px=lambda P:np.array([[(x+195)*4*16,(592-y)*4*16] for x,y in P],np.int32)
for P in karte: cv2.fillPoly(mk,[px(P)],(168,150,140),cv2.LINE_AA,4); cv2.polylines(mk,[px(P)],True,(140,122,112),1,cv2.LINE_AA,4)
for o in roh:
    if any(Polygon(o['p']).intersects(w) for w in WAHRZEICHEN.values()): cv2.fillPoly(mk,[px(o['p'])],(70,120,205),cv2.LINE_AA,4)
cv2.imwrite(aus+'/minikarte.png',cv2.resize(mk,None,fx=.5,fy=.5,interpolation=cv2.INTER_AREA))
t=schreibe_glb(aus+'/stadt.glb',zellen); import os
print('echte Haeuser',len(karte),'Kulisse',kul,stat,'Zellen',len(zellen),'Dreiecke',t,'MB',round(os.path.getsize(aus+'/stadt.glb')/1e6,1))
