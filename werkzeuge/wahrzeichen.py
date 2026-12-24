"""Von Hand modellierte Wahrzeichen -> assets/wahrzeichen/*.glb (in Blender weiter bearbeitbar)."""
import json, math, sys
import shapely
from shapely.geometry import Polygon, Point
from shapely.ops import unary_union
from shapely import affinity
from geo import *
PUTZ,STEIN,GLAS,RAHM,GOLD,PAT,ZIEGEL='#F3ECD8','#BDB294','#2F3F52','#FBF8EE','#E2A52C','#62AD94','#D0532E'
def fenster(m,R,u,z,w,h,n=.0,dach=None,art='r',stein=STEIN):
    """Fenster mit Rahmen; dach: None | 'gerade' | 'dreieck'"""
    if art=='o': scheibe(m,R,u,z+h/2,w/2+.22,n+.05,stein,ro=h/2+.22); scheibe(m,R,u,z+h/2,w/2,n+.1,GLAS,ro=h/2); return
    if art=='b': bogen(m,R,u,w+.5,z-.2,z+h+.25,n+.05,stein); bogen(m,R,u,w,z,z+h,n+.1,GLAS)
    else: tafel(m,R,u-w/2-.25,u+w/2+.25,z-.25,z+h+.2,n+.05,stein); tafel(m,R,u-w/2,u+w/2,z,z+h,n+.1,GLAS)
    if h>1.7: tafel(m,R,u-.05,u+.05,z,z+h*(.62 if art=='b' else 1),n+.13,RAHM); tafel(m,R,u-w/2,u+w/2,z+h*.62-.05,z+h*.62+.05,n+.13,RAHM)
    if dach=='gerade': quader(m,R,u-w/2-.45,u+w/2+.45,n,n+.35,z+h+.35,z+h+.6,stein,boden=True)
    if dach=='dreieck':
        a,b,zz=u-w/2-.5,u+w/2+.5,z+h+.3; p=R.p; nn=n+.35
        m.flaeche([p(a,nn,zz),p(b,nn,zz),p(u,nn,zz+.95)],stein); m.flaeche([p(b,n,zz),p(u,n,zz+.95),p(u,nn,zz+.95),p(b,nn,zz)][::-1],stein); m.flaeche([p(a,nn,zz),p(u,nn,zz+.95),p(u,n,zz+.95),p(a,n,zz)],stein); m.flaeche([p(a,n,zz),p(b,n,zz),p(b,nn,zz),p(a,nn,zz)],stein)
def gesims(m,R,a,b,z,n=.0,h=.5,t=.45,c=STEIN): quader(m,R,a,b,n-.2,n+t,z,z+h,c,boden=True)
def quadern(m,R,u,z0,z1,w=1.1,n=0,c=STEIN,links=True):
    z=z0;k=0
    while z<z1-.3: 
        b=w if k%2 else w*.62; h=min(.95,z1-z); a=(u,u+b) if links else (u-b,u); tafel(m,R,a[0],a[1],z+.05,z+h-.05,n+.05,c); z+=.95;k+=1
def bruestung(m,R,a,b,z,n=0.,c=STEIN):
    quader(m,R,a,b,n-.3,n+.1,z,z+.22,c); quader(m,R,a,b,n-.3,n+.1,z+1.1,z+1.35,c,boden=True); k=max(2,int((b-a)/.75))
    for j in range(k+1):
        u=a+.15+(b-a-.3)*j/k; tafel(m,R,u-.14,u+.14,z+.2,z+1.12,n,c); p=R.p; m.flaeche([p(u+.14,n-.2,z+.2),p(u-.14,n-.2,z+.2),p(u-.14,n-.2,z+1.12),p(u+.14,n-.2,z+1.12)],c)
def zwiebel(m,x,y,z,r,c=PAT,seg=16,h=1.):
    P=[(r*1.0,0),(r*1.13,.25*r),(r*1.17,.62*r),(r*1.06,1.0*r),(r*.8,1.36*r),(r*.46,1.62*r),(r*.22,1.86*r),(r*.12,2.2*r),(r*.05,2.75*r)]
    drehkoerper(m,x,y,[(a,z+b*h) for a,b in P],seg,c); t=z+2.75*r*h; kugel(m,x,y,t+.35,.42,GOLD,8,5); drehkoerper(m,x,y,[(.06,t+.6),(.04,t+2.1),(0,t+2.2)],5,GOLD)
def adler(m,R,u,z,s,n):
    f=lambda x,y,a,b,w:affinity.translate(affinity.rotate(affinity.scale(Point(0,0).buffer(1,8),a,b),w,origin=(0,0)),x,y)
    T=[f(0,.02,.15,.42,0),f(0,-.62,.09,.3,0)]
    for q in(1,-1):
        T+=[f(q*.12,.52,.07,.2,-q*22),f(q*.2,.7,.1,.085,0),Polygon([(q*.27,.76),(q*.44,.68),(q*.27,.64)]),f(q*.17,-.55,.07,.3,q*24),f(q*.2,-.36,.05,.2,q*50),f(q*.3,.3,.26,.12,q*25)]
        for k,(w,l) in enumerate([(62,.44),(38,.5),(14,.5),(-10,.47),(-34,.42),(-56,.36)]): T.append(f(q*(.42+.2*math.cos(math.radians(w))),.3+.33*math.sin(math.radians(w)),l*.62,.075,q*w))
    g=unary_union(T)
    for t in shapely.constrained_delaunay_triangles(g).geoms:
        c=list(shapely.geometry.polygon.orient(t).exterior.coords)[:3]; m.flaeche([R.p(u+x*s,n,z+y*s) for x,y in c],'#1F1A17')
def uhr(m,R,u,z,r,n,blatt='#23262B',ziffer=GOLD):
    scheibe(m,R,u,z,r*1.12,n,ziffer); scheibe(m,R,u,z,r,n+.04,blatt)
    for k in range(12):
        a=math.pi*k/6; x,y=math.cos(a),math.sin(a); q=[(.74,-.05),(.93,-.05),(.93,.05),(.74,.05)]; m.flaeche([R.p(u+r*(i*x-j*y),n+.08,z+r*(i*y+j*x)) for i,j in q],ziffer)
    for a,l,b in((math.radians(60),.5,.06),(math.radians(-35),.72,.045)):
        x,y=math.cos(a),math.sin(a); m.flaeche([R.p(u+r*(i*x-j*y),n+.1,z+r*(i*y+j*x)) for i,j in((-.1,-b),(l,-b),(l,b),(-.1,b))],ziffer)

# ---------------------------------------------------------------- Rathaus (Elias Holl, 1615-1624)
def rathaus():
    m=Netz(); B,T=46.6,35.; W=Rahmen((31.4,-.83),(2.42,-46.56)); O=Rahmen(tuple(W.p(B,-T,0)[:2]),-W.u[:2]); N=Rahmen(tuple(W.p(0,-T,0)[:2]),tuple((W.p(0,0,0)-W.p(0,-T,0))[:2])); S=Rahmen(tuple(W.p(B,0,0)[:2]),-N.u[:2])
    quader(m,W,0,B,-T,0,0,24.6,PUTZ); quader(m,W,0,B,-T-.25,.25,0,.9,STEIN)
    ax=[2.25,5.15,8.05,10.95]; ax+= [B-a for a in ax[::-1]]; mi=[15.35+3.18*k for k in range(6)]
    for R,haupt in((W,1),(O,0)):
        quader(m,R,13,33.6,-T/2,.35,0,35.2,PUTZ)
        for u in ax:
            fenster(m,R,u,1.5,1.25,1.1); fenster(m,R,u,5.,1.3,1.35); fenster(m,R,u,9.2,1.45,2.7,dach='gerade'); fenster(m,R,u,14.3,1.45,3.2,dach='dreieck'); fenster(m,R,u,20.9,1.4,1.45)
        for u in mi:
            t=abs(u-23.3)<2
            if not(t and haupt): fenster(m,R,u,1.4,1.5,5.,.35,art='b')
            fenster(m,R,u,9.2,1.5,2.9,.35,dach='dreieck'); fenster(m,R,u,14.6,1.6,5.,.35,dach='gerade'); fenster(m,R,u,21.3,1.5,2.,.35,art='o'); fenster(m,R,u,26.3,1.5,1.6,.35); fenster(m,R,u,31.,1.5,1.7,.35)
        for u,l in((0,1),(B,0)): quadern(m,R,u,1,24.4,1.5,0,links=l)
        for u in(13,33.6): tafel(m,R,u-(.0 if u<20 else .95),u+(.95 if u<20 else 0),.9,35,.42,STEIN)
        for u in mi[:-1]: tafel(m,R,u+1.59-.22,u+1.59+.22,24.9,34.6,.4,STEIN); tafel(m,R,u+1.59-.18,u+1.59+.18,13.8,24.2,.4,STEIN)
        for z in(7.6,13.3,19.6): 
            if z!=19.6: gesims(m,R,13,33.6,z,.35,.35,.3)
        gesims(m,R,0,13,7.7,0,.3,.25); gesims(m,R,33.6,B,7.7,0,.3,.25); gesims(m,R,0,B,23.7,0,.9,.75); gesims(m,R,13,33.6,24.,.35,.7,.6); gesims(m,R,13,33.6,29.4,.35,.4,.35); gesims(m,R,12.6,34.,34.4,.35,.9,.8)
        bruestung(m,R,0,13,24.6); bruestung(m,R,33.6,B,24.6)
        # Giebel mit Voluten
        quader(m,R,16.2,30.4,-9,.3,35.2,42.2,PUTZ)
        for q,u0 in((1,16.2),(-1,30.4)):
            P=[(0,0),(-2.9,0),(-3.1,.7),(-2.7,1.5),(-1.9,1.6),(-1.1,2.1),(-.7,3.2),(-.5,4.6),(0,5.4)]; P=[(u0+q*a,b) for a,b in P]
            m.flaeche([R.p(a,.3,35.2+b) for a,b in(P[::-1] if q>0 else P)],STEIN); m.flaeche([R.p(a,-.5,35.2+b) for a,b in(P if q>0 else P[::-1])],STEIN)
            for a,b in zip(P[1:-1],P[2:]): f=[R.p(a[0],.3,35.2+a[1]),R.p(b[0],.3,35.2+b[1]),R.p(b[0],-.5,35.2+b[1]),R.p(a[0],-.5,35.2+a[1])]; m.flaeche(f if q>0 else f[::-1],STEIN)
            scheibe(m,R,u0-q*1.95,36.0,.72,.36,PUTZ,14); scheibe(m,R,u0-q*1.95,36.0,.36,.4,STEIN,12); kugel(m,*R.p(u0+q*.6,-.2,43.6),.55,PAT,8,5)
        for u in(16.7,20.1,26.5,29.9): tafel(m,R,u-.42,u+.42,35.3,41.6,.36,STEIN)
        for u in(18.4,28.2): fenster(m,R,u,36.2,1.35,3.9,.3,art='b')
        tafel(m,R,20.55,26.05,35.6,41.1,.38,STEIN); tafel(m,R,20.85,25.75,35.9,40.8,.44,GOLD if haupt else PUTZ)
        if haupt: adler(m,R,23.3,38.35,2.35,.5)
        gesims(m,R,15.7,30.9,41.7,.3,.7,.6); p=R.p
        m.flaeche([p(16,.35,42.4),p(30.6,.35,42.4),p(23.3,.35,46.4)],PUTZ); 
        for a,b in(((15.6,42.3),(23.3,46.7)),((23.3,46.7),(31.,42.3))):
            m.flaeche([p(a[0],.9,a[1]),p(b[0],.9,b[1]),p(b[0],-9,b[1]),p(a[0],-9,a[1])],STEIN); m.flaeche([p(a[0],.9,a[1]-.55),p(b[0],.9,b[1]-.55),p(b[0],.9,b[1]),p(a[0],.9,a[1])],STEIN)
    R=W
    # Portal mit Balkon
    bogen(m,R,23.3,5.,.9,7.4,.45,STEIN,12); bogen(m,R,23.3,3.7,.9,6.5,.55,'#3B2A20',12); tafel(m,R,23.25,23.35,.9,6.4,.6,'#7A5B35')
    for u in(20.2,26.4): x,y,_=R.p(u,1.5,0); drehkoerper(m,x,y,[(.55,0),(.55,1.),(.38,1.1),(.34,6.9),(.55,7.2),(.55,7.5)],10,STEIN)
    quader(m,R,19.3,27.3,.3,2.2,7.5,8.05,STEIN,boden=True); bruestung(m,R,19.4,27.2,8.05,2.1)
    for u in(5.15,B-5.15): tafel(m,R,u-1.2,u+1.2,.9,4.3,.1,STEIN); tafel(m,R,u-.8,u+.8,.9,3.6,.16,'#3B2A20')
    # Hauptdach und Flachdaecher
    p=R.p; a,b,c,z0,z1=13.,33.6,23.3,35.2,45.6
    m.flaeche([p(a,-.5,z0),p(c,-.5,z1),p(c,-T+.5,z1),p(a,-T+.5,z0)][::-1],'#8C5A48'); m.flaeche([p(b,-.5,z0),p(c,-.5,z1),p(c,-T+.5,z1),p(b,-T+.5,z0)],'#8C5A48')
    # Seitenfassaden
    for R2 in(N,S):
        for k in range(9):
            u=2.6+k*3.72
            for z,h,d in((1.5,1.2,None),(5.,1.4,None),(9.2,2.7,'gerade'),(14.3,3.2,'dreieck'),(20.9,1.5,None)): fenster(m,R2,u,z,1.45,h,0,d)
        gesims(m,R2,0,T,7.7,0,.3,.25); gesims(m,R2,0,T,23.7,0,.9,.75); quadern(m,R2,0,1,24.4,1.5,0,links=True); quadern(m,R2,T,1,24.4,1.5,0,links=False); bruestung(m,R2,0,12.6,24.6); bruestung(m,R2,22.4,T,24.6)
    # Zwiebeltuerme
    for u in(5.,B-5.):
        quader(m,W,u-4.9,u+4.9,-22.4,-12.6,24.6,31.2,PUTZ); quader(m,W,u-5.2,u+5.2,-22.7,-12.3,31.2,31.9,STEIN,boden=True); x,y,_=W.p(u,-17.5,0); dr=math.atan2(W.u[1],W.u[0])+math.pi/8
        for R2,o in((W,-12.6),(O,-12.6)): fenster(m,R2,u if R2 is W else B-u,26.6,1.4,2.2,o)
        drehkoerper(m,x,y,[(4.75,31.9),(4.75,42.6)],8,PUTZ,dr); drehkoerper(m,x,y,[(5.,36.4),(5.,36.8)],8,STEIN,dr); drehkoerper(m,x,y,[(4.75,42.2),(5.3,42.5),(5.45,43.2),(4.6,43.3)],8,STEIN,dr)
        for k in range(8):
            w=dr+math.pi/8+k*math.pi/4; ap=4.75*math.cos(math.pi/8); R3=Rahmen((x+ap*math.cos(w),y+ap*math.sin(w)),(-math.sin(w),math.cos(w)))
            fenster(m,R3,0,33.,1.1,2.4,0,art='b'); fenster(m,R3,0,37.6,1.1,2.4,0,art='b'); fenster(m,R3,0,40.7,.9,.9,0,art='o'); 
            for q in(-1,1): tafel(m,R3,q*1.78-.2,q*1.78+.2,31.9,42.2,.04,STEIN)
        zwiebel(m,x,y,43.2,4.55,h=.98)
    for u,n in((.7,-.7),(B-.7,-.7),(.7,-T+.7),(B-.7,-T+.7)): x,y,_=W.p(u,n,0); drehkoerper(m,x,y,[(.62,25.9),(.62,26.6),(.45,26.7),(.12,31.6),(0,31.8)],4,'#A9B4B0',.8)
    # Zirbelnuss (Stadtpyr) auf dem Giebel
    x,y,_=W.p(23.3,-.1,0); drehkoerper(m,x,y,[(.7,46.4),(.45,47.2),(.6,47.4)],8,PAT); drehkoerper(m,x,y,[(.35,47.4),(.95,48.1),(1.02,48.8),(.75,49.7),(.3,50.4),(0,50.7)],9,PAT)
    return {'Rathaus':{'Stein':m}}

# ---------------------------------------------------------------- Perlachturm und St. Peter
def perlach():
    m=Netz(); PU,ST,OB='#F5F1E5','#B0A78E','#9C8E79'
    W=Rahmen((18.8,37.56),(4.24,-27.48)); L,T=27.8,12.; O=Rahmen(tuple(W.p(L,-T,0)[:2]),-W.u[:2]); N=Rahmen(tuple(W.p(0,-T,0)[:2]),tuple((W.p(0,0,0)-W.p(0,-T,0))[:2])); S=Rahmen(tuple(W.p(L,0,0)[:2]),-N.u[:2])
    quader(m,W,0,L,-T,0,0,13.4,ST)
    for R,l in((W,L),(S,T),(N,T)):
        for a,b in(((.8,6.6),(l-6.6,l-.8)) if l>20 else ((3.4,l-3.4),)):
            tafel(m,R,a,b,3.9,12.3,.06,PU)
            for k in range(9): z=3.9+k*.93; tafel(m,R,a-.02,a+(.7 if k%2 else .3),z,z+.9,.09,ST); tafel(m,R,b-(.7 if k%2 else .3),b+.02,z,z+.9,.09,ST)
        if l>20:
            for u in(10.4,L-10.4): fenster(m,R,u,7.2,.9,2.1,0,art='b',stein='#8E866F')
            for z in(4.2,5.9,7.6,9.3,11.): tafel(m,R,7.4,l-7.4,z,z+.12,.05,'#978E76')
        gesims(m,R,-.3,l+.3,13.,0,.5,.5,ST); bruestung(m,R,0,l,13.5,0,ST)
        p=R.p; m.flaeche([p(-.2,2.4,2.9),p(l+.2,2.4,2.9),p(l+.2,.05,3.7),p(-.2,.05,3.7)],PAT); m.flaeche([p(l+.2,2.4,2.9),p(-.2,2.4,2.9),p(-.2,.05,2.9),p(l+.2,.05,2.9)],'#4B8A75'); m.flaeche([p(-.2,2.42,2.6),p(l+.2,2.42,2.6),p(l+.2,2.42,2.95),p(-.2,2.42,2.95)],'#4F9780')
        k=int(l/3.4)
        for j in range(k): u=l*(j+.5)/k; tafel(m,R,u-1.25,u+1.25,.5,2.6,.08,'#7D6A4E'); tafel(m,R,u-1.1,u+1.1,.65,2.45,.12,'#F2D58A' if j%3 else GLAS)
    um,nm=L*.52,-5.6; b=4.45; cx,cy,_=W.p(um,nm,0); ri=[Rahmen(tuple(W.p(um-b,nm+b,0)[:2]),W.u[:2]),Rahmen(tuple(W.p(um+b,nm+b,0)[:2]),-W.n[:2]),Rahmen(tuple(W.p(um+b,nm-b,0)[:2]),-W.u[:2]),Rahmen(tuple(W.p(um-b,nm-b,0)[:2]),W.n[:2])]
    quader(m,ri[0],0,2*b,-2*b,0,13.4,45.4,PU)
    for R in ri:
        for a,c in((0,1.25),(2*b-1.25,2*b)): tafel(m,R,a,c,13.6,44.6,.1,ST)
        for z in(21.8,27.9,33.6,38.9): gesims(m,R,0,2*b,z,.05,.3,.22,'#8E866F')
        for z in(22.1,28.2): 
            for j in range(11): tafel(m,R,1.35+j*.57,1.6+j*.57,z-.55,z-.3,.08,'#8E866F')
        uhr(m,R,b,36.3,1.95,.12); fenster(m,R,b,17.,.8,2.2,.02,art='b',stein=ST)
        for q in(-1.15,1.15): fenster(m,R,b+q,39.9,1.35,3.5,.02,art='b',stein=ST)
        quader(m,R,-.75,2*b+.75,-.2,.75,44.6,45.6,ST,boden=True); bruestung(m,R,-.7,2*b+.7,45.6,.7,ST)
    q=3.55; R=Rahmen(tuple(W.p(um-q,nm+q,0)[:2]),W.u[:2]); quader(m,R,0,2*q,-2*q,0,45.4,51.,OB); quader(m,R,-.35,2*q+.35,-2*q-.35,.35,48.2,48.7,OB,boden=True); quader(m,R,-.45,2*q+.45,-2*q-.45,.45,50.6,51.5,OB,boden=True)
    dr=math.atan2(W.u[1],W.u[0])+math.pi/8; drehkoerper(m,cx,cy,[(3.5,51.5),(3.5,52.6),(3.15,52.7),(3.15,57.4),(3.75,57.7),(3.75,58.4)],8,OB,dr)
    for k in range(8):
        w=dr+math.pi/8+k*math.pi/4; ap=3.15*math.cos(math.pi/8); R3=Rahmen((cx+ap*math.cos(w),cy+ap*math.sin(w)),(-math.sin(w),math.cos(w))); bogen(m,R3,0,1.35,52.9,56.8,.05,'#26303A')
    drehkoerper(m,cx,cy,[(3.75,58.4),(3.85,59.),(3.4,60.2),(2.4,61.2),(1.35,61.8),(1.05,62.2),(1.05,64.6),(1.35,64.8),(1.0,65.5),(.4,66.3),(.18,67.2),(.1,68.6)],12,PAT)
    for k in range(6): w=k*math.pi/3; R3=Rahmen((cx+1.0*math.cos(w),cy+1.0*math.sin(w)),(-math.sin(w),math.cos(w))); bogen(m,R3,0,.6,62.5,64.3,.08,'#26303A')
    kugel(m,cx,cy,68.9,.42,GOLD,8,5); R3=Rahmen((cx,cy),W.u[:2])
    for s in(1,-1): m.flaeche([R3.p(a*1.0,.05*s,69.2+c) for a,c in([(-.15,0),(.15,0),(.35,1.),(.95,1.3),(.3,1.45),(.12,2.),(-.12,2.),(-.35,1.2)][::s])],GOLD)
    # Kirchenschiff
    G=Rahmen((28.4,17.6),(21.6,3.1)); l,t,h,f=22.6,17.6,12.6,23.4; p=G.p; RO=ZIEGEL; WA='#DCD0B4'
    quader(m,G,0,l,-t,0,0,h,WA,deckel=False); e=7.
    m.flaeche([p(-.2,.5,h-.3),p(l+.5,.5,h-.3),p(l-e,-t/2,f),p(-.2,-t/2,f)],RO); m.flaeche([p(l+.5,-t-.5,h-.3),p(-.2,-t-.5,h-.3),p(-.2,-t/2,f),p(l-e,-t/2,f)],RO); m.flaeche([p(l+.5,.5,h-.3),p(l+.5,-t-.5,h-.3),p(l-e,-t/2,f)],RO); m.flaeche([p(-.1,-t,h),p(-.1,0,h),p(-.1,-t/2,f-.1)],WA)
    for k in range(4): fenster(m,G,4+k*5,5.6,1.5,4.8,0,art='b'); quader(m,G,1.2+k*5,2.2+k*5,-.1,.7,0,9.5,WA)
    for k in range(4): R4=Rahmen(tuple(p(l,-t,0)[:2]),-G.u[:2]); fenster(m,R4,3+k*5,5.6,1.5,4.8,0,art='b')
    A=Rahmen((33.4,14.2),(16.6,2.6)); quader(m,A,0,16.8,-4.2,0,0,3.6,'#C9BC9C'); m.flaeche([A.p(-.3,1.4,3.),A.p(17.1,1.4,3.),A.p(17.1,-4.2,4.6),A.p(-.3,-4.2,4.6)],PAT)
    for k in range(4): tafel(m,A,1+k*4,4.2+k*4,.6,2.7,.06,'#F2D58A' if k%2 else GLAS)
    return {'Perlachturm':{'Stein':m}}

# ---------------------------------------------------------------- Prachtbrunnen
BR='#4E6B5A'
def figur(m,x,y,z,s,w,pose):
    c,si=math.cos(w),math.sin(w); P=lambda a,b,h:(x+s*(a*c-b*si),y+s*(a*si+b*c),z+s*h)
    drehkoerper(m,x,y,[(.42*s,z),(.36*s,z+.5*s),(.3*s,z+1.0*s),(.34*s,z+1.35*s),(.36*s,z+1.6*s),(.16*s,z+1.78*s),(.1*s,z+1.86*s)],8,BR); kugel(m,*P(0,0,2.03),.2*s,BR,8,6,1.2)
    def arm(a,b,r=.085,r2=None,hand=True):
        a,b=np.array(P(*a)),np.array(P(*b)); d=b-a; d/=np.linalg.norm(d); q=np.cross(d,[0,0,1.] if abs(d[2])<.9 else [1.,0,0]); q/=np.linalg.norm(q); o=np.cross(d,q); r2=r2 or r*.75; k=7
        E=lambda c,rr,i:c+rr*s*(math.cos(2*math.pi*i/k)*q+math.sin(2*math.pi*i/k)*o)
        for i in range(k): m.flaeche([E(a,r,i+1),E(a,r,i),E(b,r2,i),E(b,r2,i+1)],BR)
        m.flaeche([E(b,r2,i) for i in range(k)][::-1],BR); hand and kugel(m,*b,r2*1.35*s,BR,6,4)
    if pose=='augustus': arm((.05,-.3,1.55),(.75,-.42,1.95)); arm((.0,.3,1.55),(.12,.45,.95)); arm((-.16,.2,1.5),(-.26,.34,.25),.12,.17,False)
    elif pose=='merkur': arm((.05,-.3,1.55),(.2,-.62,2.35)); arm((.2,-.62,2.0),(.24,-.68,3.),.035,.035); arm((0,.3,1.55),(.35,.5,1.0))
    else: arm((.05,-.3,1.55),(-.1,-.6,2.3),.12); arm((-.1,-.6,2.3),(.42,-.42,2.95),.06,.15); arm((0,.3,1.55),(.55,.35,1.3),.12); arm((.55,.1,0),(.7,.25,.9),.2,.14)
def brunnen(name,x,y,r,h,s,w,pose,eck=8):
    m=Netz(); S2='#C9BFA6'; dr=math.pi/eck
    drehkoerper(m,x,y,[(r+.7,0),(r+.7,.22),(r+.1,.22),(r+.15,.95),(r+.3,1.12),(r-.15,1.12),(r-.2,.55)],eck,S2,dr); m.flaeche([(x+(r-.15)*math.cos(dr+2*math.pi*k/eck),y+(r-.15)*math.sin(dr+2*math.pi*k/eck),.8) for k in range(eck)],'#7FC4D6')
    drehkoerper(m,x,y,[(r*.36,.5),(r*.36,1.5),(r*.25,1.7),(r*.2,h*.55),(r*.26,h*.62),(r*.17,h*.7),(r*.15,h*.95),(r*.22,h)],8,S2,.39); figur(m,x,y,h,s,w,pose)
    for k in range(4):
        a=dr+math.pi/4+k*math.pi/2; px,py=x+(r-.1)*math.cos(a),y+(r-.1)*math.sin(a); kugel(m,px,py,1.45,.42,BR,8,5); kugel(m,px+.12*math.cos(a+1.2),py+.12*math.sin(a+1.2),2.0,.22,BR,7,5); kugel(m,px+.5*math.cos(a+1.6),py+.5*math.sin(a+1.6),1.35,.3,BR,7,4)
        b=a+math.pi/4; drehkoerper(m,x+r*.36*math.cos(b),y+r*.36*math.sin(b),[(.2,1.4),(.28,1.9),(.12,2.5),(0,2.55)],6,BR)
    for k in range(eck*5):
        a=dr+2*math.pi*k/(eck*5); ra=(r+.62)*math.cos(math.pi/eck)/math.cos((a-dr)%(2*math.pi/eck)-math.pi/eck); drehkoerper(m,x+ra*math.cos(a),y+ra*math.sin(a),[(.035,.2),(.035,1.35),(0,1.5)],4,'#2B3A35')
    return {name:{'Stein':m}}

# ---------------------------------------------------------------- Dom
def schiff(m,R,a,b,n0,n1,h,f,wand,dach,walm0=0,walm1=0,fen=0,fh=6,fz=4,fw=1.7,strebe=True):
    p=R.p; c=(n0+n1)/2; quader(m,R,a,b,n0,n1,0,h,wand,deckel=False)
    m.flaeche([p(a-.3,n1+.5,h-.2),p(b+.3,n1+.5,h-.2),p(b-walm1,c,f),p(a+walm0,c,f)],dach); m.flaeche([p(b+.3,n0-.5,h-.2),p(a-.3,n0-.5,h-.2),p(a+walm0,c,f),p(b-walm1,c,f)],dach)
    for u,w,q in((a-.3,walm0,1),(b+.3,walm1,-1)):
        P=[p(u,n0-.5 if w else n0,h-.2),p(u,n1+.5 if w else n1,h-.2),p(a+walm0 if q>0 else b-walm1,c,f)]; m.flaeche(P if q>0 else P[::-1],dach if w else wand)
    if fen:
        for Rr,n in((R,n1),(Rahmen(tuple(p(b,0,0)[:2]),-R.u[:2]),-n0)):
            for k in range(fen):
                u=(k+.5)*(b-a)/fen+(a if Rr is R else 0); spitzbogen(m,Rr,u,fw+.6,fz-.3,fz+fh+.4,n+.05,'#D8CDB0'); spitzbogen(m,Rr,u,fw,fz,fz+fh,n+.1,GLAS); tafel(m,Rr,u-.06,u+.06,fz,fz+fh*.8,n+.14,'#D8CDB0')
                if strebe: quader(m,Rr,u-(b-a)/fen/2-.45,u-(b-a)/fen/2+.45,n-.1,n+1.3,0,h*.82,wand)
def dom():
    m=Netz(); u0=json.load(open(sys.argv[1]+'/umrisse.json')); g=next(Polygon(o['p']) for o in u0 if Polygon(o['p']).contains(Point(-100,440)) and Polygon(o['p']).area>3000)
    e=list(g.minimum_rotated_rectangle.exterior.coords); k=max(range(4),key=lambda i:math.dist(e[i],e[i+1])); d=np.array(e[k+1])-np.array(e[k]); d=d if d[0]>0 else -d; l=np.linalg.norm(d); d/=l; c=np.array(g.minimum_rotated_rectangle.centroid.coords[0]); R=Rahmen(tuple(c-d*l/2),d); W_,D_='#F1EDE2','#C4502F'; BA='#BE947A'
    schiff(m,R,6,62,-8,8,19,31,W_,D_,0,0,8,5,12,1.6,False); schiff(m,R,6,60,8,20,9,12.5,W_,D_,3,3,7,4,3.2,1.5); schiff(m,R,6,60,-20,-8,9,12.5,W_,D_,3,3,7,4,3.2,1.5)
    schiff(m,R,60,l-8,-10,10,24,40,W_,D_,0,11,6,14,6,2.0); schiff(m,R,64,l-4,10,19,11,14,W_,D_,2,6,5,5.5,3,1.8); schiff(m,R,64,l-4,-19,-10,11,14,W_,D_,2,6,5,5.5,3,1.8)
    x,y,_=R.p(l-8,0,0); drehkoerper(m,x,y,[(10,0),(10,23.6)],10,W_,math.atan2(d[1],d[0])); drehkoerper(m,x,y,[(10.6,23.6),(0,39)],10,D_,math.atan2(d[1],d[0]))
    for s in(1,-1):
        for F in(Rahmen(tuple(R.p(56,s*13+3.9,0)[:2]),R.u[:2]),):
            pass
        b=3.9; zc=R.p(60,s*14,0); Fs=[Rahmen(tuple(R.p(60-b,s*14+b,0)[:2]),R.u[:2]),Rahmen(tuple(R.p(60+b,s*14+b,0)[:2]),-R.n[:2]),Rahmen(tuple(R.p(60+b,s*14-b,0)[:2]),-R.u[:2]),Rahmen(tuple(R.p(60-b,s*14-b,0)[:2]),R.n[:2])]
        quader(m,Fs[0],0,2*b,-2*b,0,0,40,BA)
        for F in Fs:
            for z in(16,22.5,29,35.5): gesims(m,F,0,2*b,z,0,.35,.2,'#E4D8C0')
            for z in(18,24.5): 
                for q in(-1.2,1.2): fenster(m,F,b+q,z,1.1,2.6,0,art='b',stein='#E4D8C0')
            for q in(-1.5,0,1.5): fenster(m,F,b+q,36.3,1.0,2.3,0,art='b',stein='#E4D8C0')
            uhr(m,F,b,32.3,1.5,.08); m.flaeche([F.p(0,.1,40),F.p(2*b,.1,40),F.p(b,.1,47)],BA); fenster(m,F,b,41.2,.9,2.,.12,art='b',stein='#E4D8C0')
            m.flaeche([F.p(-.2,.35,39.8),F.p(b,.35,47.3),F.p(b,-b,52.5)][::-1],PAT); m.flaeche([F.p(b,.35,47.3),F.p(2*b+.2,.35,39.8),F.p(b,-b,52.5)][::-1],PAT)
        drehkoerper(m,zc[0],zc[1],[(3.7,44.5),(.12,64.5)],8,PAT,math.atan2(d[1],d[0])+math.pi/8); kugel(m,zc[0],zc[1],64.9,.45,GOLD,8,5); drehkoerper(m,zc[0],zc[1],[(.06,65.2),(.05,67.2),(0,67.3)],4,GOLD)
    return {'Dom':{'Stein':m}}

# ---------------------------------------------------------------- St. Ulrich und Afra
def ulrich():
    m=Netz(); W_,D_,SA='#F7F4EB','#CF5530','#CDBF9E'; R=Rahmen((112.5,-847.),(1,0.0))
    schiff(m,R,0,62,-23,-9.5,24,37,W_,D_,0,0,9,7,15,2.); schiff(m,R,0,60,-9.5,0,14,17.5,W_,D_,2,2,8,8,3.5,2.2); schiff(m,R,0,60,-32.5,-23,14,17.5,W_,D_,2,2,8,8,3.5,2.2)
    schiff(m,R,60,84,-24,-8.5,27,41,W_,D_,0,9,5,17,6,2.4); x,y,_=R.p(84,-16.2,0); drehkoerper(m,x,y,[(7.8,0),(7.8,26.6)],8,W_,math.pi/8); drehkoerper(m,x,y,[(8.4,26.6),(0,41)],8,D_,math.pi/8)
    x,y=187.3,-818.; Fs=[Rahmen((x-5.6,y-5.6),(1,0)),Rahmen((x+5.6,y-5.6),(0,1)),Rahmen((x+5.6,y+5.6),(-1,0)),Rahmen((x-5.6,y+5.6),(0,-1))]; b=5.6
    quader(m,Fs[0],0,2*b,-2*b,0,0,46,W_)
    for F in Fs:
        for a in(0,2*b-1.2): tafel(m,F,a,a+1.2,0,46,.08,SA)
        for z in(20,33,45.2): quader(m,F,-.4,2*b+.4,-.2,.5,z,z+.8,SA,boden=True)
        for z in(24,37): 
            for q in(-1.6,1.6): fenster(m,F,b+q,z,1.5,4,0,art='b',stein=SA)
    dr=math.pi/8; drehkoerper(m,x,y,[(5.5,46),(5.5,60.5),(6.2,61),(6.2,61.8),(4.9,62),(4.9,71.5),(5.6,72),(5.6,72.8)],8,W_,dr,cols=[W_,SA,SA,SA,W_,SA,SA])
    for k in range(8):
        w=k*math.pi/4+math.pi/4*0; ap=5.5*math.cos(math.pi/8); F=Rahmen((x+ap*math.cos(w),y+ap*math.sin(w)),(-math.sin(w),math.cos(w))); 
        for q in(-1,1): tafel(m,F,q*2.0-.28,q*2.0+.28,46,60.5,.05,SA)
        fenster(m,F,0,48.2,1.3,3.4,0,art='b',stein=SA)
        if k%2==0: uhr(m,F,0,56.6,1.75,.08,'#8E2F26')
        else: fenster(m,F,0,55.6,1.2,1.8,0,art='o',stein=SA)
        ap=4.9*math.cos(math.pi/8); F=Rahmen((x+ap*math.cos(w),y+ap*math.sin(w)),(-math.sin(w),math.cos(w))); fenster(m,F,0,63.8,1.3,3.4,0,art='b',stein=SA); fenster(m,F,0,69,.9,.9,0,art='o',stein=SA)
        for q in(-1,1): tafel(m,F,q*1.78-.24,q*1.78+.24,62,71.5,.05,SA)
    zwiebel(m,x,y,72.8,5.,h=1.0)
    # evangelisch St. Ulrich davor
    E='#EBD9A8'; U=Rahmen((166.5,-775.2),(-1,0.)); l,t=17.,38.
    q=Rahmen((149.5,-813.),(0,1)); q=Rahmen((166.5,-813),(0,1)); schiff(m,q,0,37,-17,0,14,23,E,D_,0,0,6,6.5,4,1.9,False)
    p=U.p; P=[(0,0),(l,0),(l,14),(l-1.2,15.2),(l-2.2,18.2),(l-4.6,19.6),(l-5.2,23.5),(l/2,26),(5.2,23.5),(4.6,19.6),(2.2,18.2),(1.2,15.2),(0,14)]
    for tt in shapely.constrained_delaunay_triangles(Polygon(P)).geoms:
        c=list(shapely.geometry.polygon.orient(tt).exterior.coords)[:3]; m.flaeche([p(a,1.2,b) for a,b in c],E); m.flaeche([p(a,.2,b) for a,b in c[::-1]],E)
    for a in(.0,4.2,l-5.2,l-1.0): tafel(m,U,a,a+1.0,0,13.6,1.3,RAHM)
    gesims(m,U,-.2,l+.2,13.6,1.2,.6,.4,RAHM); gesims(m,U,2,l-2,18.6,1.2,.4,.3,RAHM); bogen(m,U,l/2,3.4,.2,6.4,1.32,RAHM); bogen(m,U,l/2,2.6,.2,5.8,1.38,'#5A3B28')
    for a in(2.7,l-2.7): fenster(m,U,a,4,1.6,5,1.2,art='b',stein=RAHM)
    fenster(m,U,l/2,8.3,2.2,3.6,1.2,art='b',stein=RAHM); fenster(m,U,l/2,15.,1.8,1.8,1.2,art='o',stein=RAHM)
    cx,cy,_=p(l/2,-3.2,0); drehkoerper(m,cx,cy,[(2.5,22),(2.5,29.5),(2.9,29.8),(2.9,30.4)],8,E,dr); zwiebel(m,cx,cy,30.4,2.4,h=1.05)
    for k in range(4): w=k*math.pi/2; F=Rahmen((cx+2.31*math.cos(w),cy+2.31*math.sin(w)),(-math.sin(w),math.cos(w))); fenster(m,F,0,25.6,1.1,2.8,0,art='b',stein=RAHM)
    return {'St_Ulrich_und_Afra':{'Stein':m}}
if __name__=='__main__':
    z=sys.argv[2]
    for n,t in {'rathaus':rathaus(),'perlachturm':perlach(),'augustusbrunnen':brunnen('Augustusbrunnen',-5.2,9.9,4.6,5.2,1.45,math.radians(180),'augustus'),'merkurbrunnen':brunnen('Merkurbrunnen',36.8,-190.4,3.7,4.6,1.3,math.radians(120),'merkur',10),'herkulesbrunnen':brunnen('Herkulesbrunnen',114.1,-433.5,5.2,5.6,1.7,math.radians(100),'herkules',6),'dom':dom(),'st_ulrich':ulrich()}.items(): print(n,schreibe_glb(f'{z}/{n}.glb',t),'Dreiecke')
