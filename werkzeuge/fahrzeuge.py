"""Auto, Strassenbahn und Requisiten -> assets/fahrzeuge, assets/requisiten. Vorne = +y (in Godot -Z)."""
import math, sys
from geo import *
z_=sys.argv[1]
def spiegel(P): return [(-x,y,z) for x,y,z in P][::-1]
def beide(m,P,c): m.flaeche(P,c); m.flaeche(spiegel(P),c)
def auto():
    k=Netz(); a=Netz()
    S=[(-2.02,.44,.62,.62,.76,.86,.70,.90),(-1.94,.28,.74,.60,.87,.97,.80,1.01),(-1.25,.22,.78,.62,.90,1.02,.84,1.05),(0,.2,.78,.62,.9,1.0,.86,1.02),(.95,.2,.78,.62,.9,.97,.84,1.0),(1.7,.24,.76,.58,.88,.84,.76,.90),(2.0,.30,.68,.52,.80,.70,.68,.75),(2.08,.38,.58,.5,.70,.63,.58,.66)]
    P=[[(b0,y,z0),(b1,y,z1),(b2,y,z2),(b2*.55,y,z3)] for y,z0,b0,z1,b1,z2,b2,z3 in S]
    for A,B in zip(P[:-1],P[1:]):
        for i in range(3): beide(k,[A[i],B[i],B[i+1],A[i+1]],'#FFFFFF')
        k.flaeche([A[3],B[3],(-B[3][0],B[3][1],B[3][2]),(-A[3][0],A[3][1],A[3][2])],'#FFFFFF'); a.flaeche([B[0],A[0],(-A[0][0],*A[0][1:]),(-B[0][0],*B[0][1:])],'#1C1E22')
    for Q,r in((P[0],1),(P[-1],0)):
        f=[*Q,*[(-x,y,z) for x,y,z in Q[::-1]]]; k.flaeche(f if r else f[::-1],'#FFFFFF')
    b=[(.80,.98,1.0),(.80,-1.78,1.02)]; t=[(.60,.12,1.50),(.60,-1.32,1.50)]
    beide(k,[b[1],b[0],t[0],t[1]],'#FFFFFF'); q=lambda p:(-p[0],p[1],p[2])
    k.flaeche([b[0],q(b[0]),q(t[0]),t[0]],'#FFFFFF'); k.flaeche([q(b[1]),b[1],t[1],q(t[1])],'#FFFFFF'); k.flaeche([t[1],t[0],(0,.12,1.54),(0,-1.32,1.54)],'#FFFFFF'); k.flaeche([(0,-1.32,1.54),(0,.12,1.54),q(t[0]),q(t[1])],'#FFFFFF')
    G='#22303D'; mix=lambda A,B,f:tuple(A[i]+(B[i]-A[i])*f for i in range(3))
    def feld(A,B,C,D,u0,u1,v0,v1,o,c,sp=False):
        f=lambda u,v:np.array(mix(mix(A,B,u),mix(D,C,u),v)); Pn=[f(u0,v0),f(u1,v0),f(u1,v1),f(u0,v1)]; n=np.cross(Pn[1]-Pn[0],Pn[3]-Pn[0]); n/=np.linalg.norm(n); Pn=[tuple(p+n*o) for p in Pn]; a.flaeche(Pn,c); sp and a.flaeche(spiegel(Pn),c)
    feld(b[0],q(b[0]),q(t[0]),t[0],.06,.94,.08,.93,.012,G); feld(q(b[1]),b[1],t[1],q(t[1]),.08,.92,.12,.9,.012,G)
    feld(b[1],b[0],t[0],t[1],.10,.47,.12,.9,.012,G,True); feld(b[1],b[0],t[0],t[1],.51,.86,.12,.9,.012,G,True)
    for y in(1.28,-1.28):
        for s in(1,-1): R=Rahmen((s*.905,y,0),(0,s)); a.flaeche([R.p(.41*math.cos(math.pi*i/10),0,.36+.41*math.sin(math.pi*i/10)) for i in range(11)],'#1C1E22')
    V=Rahmen((0,2.0,0),(-1,0)); H=Rahmen((0,-2.0,0),(1,0))
    for s in(1,-1):
        tafel(a,V,s*.55-.16,s*.55+.16,.60,.74,.085,'#FFF6D8'); tafel(a,H,s*.60-.13,s*.60+.13,.66,.88,.03,'#D8261C'); quader(a,Rahmen((s*.92,.72,0),(1,0)),-.09,.09,-.05,.07,1.0,1.14,'#1C1E22')
    tafel(a,V,-.34,.34,.42,.60,.09,'#1C1E22'); tafel(a,V,-.27,.27,.31,.43,.10,'#F4F4F0'); tafel(a,V,-.27,-.22,.31,.43,.104,'#1B4FA0'); tafel(a,H,-.27,.27,.70,.82,.035,'#F4F4F0'); tafel(a,H,-.27,-.22,.70,.82,.04,'#1B4FA0'); tafel(a,H,-.72,.72,.34,.46,.03,'#1C1E22')
    r=Netz(); n=16; w=.11
    for i in range(n):
        A,B=2*math.pi*i/n,2*math.pi*(i+1)/n; p=lambda t,q,x:(x,q*math.cos(t),q*math.sin(t))
        r.flaeche([p(A,.33,-w),p(A,.33,w),p(B,.33,w),p(B,.33,-w)][::-1],'#1B1C1F'); 
        for s in(1,-1):
            for f,c in(([p(0 if 0 else A,.33,s*w),p(B,.33,s*w),p(B,.22,s*w),p(A,.22,s*w)],'#1B1C1F'),([p(A,.22,s*w*.8),p(B,.22,s*w*.8),(s*w*.95,0,0)],'#C9CED3' if i%4<3 else '#5A6067')): r.flaeche(f if s>0 else f[::-1],c)
    return {'Karosserie':{'Lack':k,'Stein':a},'Rad':{'Stein':r}}
def tram():
    WE,GR,RO,GL='#F4F3EE','#23513F','#C8322B','#26323B'
    def wagen(L,kopf):
        m=Netz(); y0,y1=-L/2,L/2; b=1.15; ye=y1-(1.7 if kopf else 0)
        for s in(1,-1):
            R=Rahmen((s*b,0,0),(0,s)); a0,a1=(y0,ye) if s>0 else(-ye,-y0)
            for z0,z1,c in((.28,1.05,GR),(1.05,1.22,WE),(1.22,2.5,GL),(2.5,2.62,GR),(2.62,2.8,RO),(2.8,3.15,WE)): tafel(m,R,a0,a1,z0,z1,0,c)
            n=max(2,int((a1-a0)/1.55))
            for i in range(n+1): u=a0+(a1-a0)*i/n; tafel(m,R,max(a0,u-.09),min(a1,u+.09),1.2,2.52,.012,GR if i%2 else WE)
            for i in range(n):
                if i%3==1: u=a0+(a1-a0)*(i+.5)/n; tafel(m,R,u-.62,u+.62,.45,2.42,.02,GL); tafel(m,R,u-.03,u+.03,.45,2.42,.03,WE); tafel(m,R,u-.62,u+.62,.45,.95,.028,WE)
            m.flaeche([(s*b,a,3.15) for a in((y0,ye) if s>0 else(ye,y0))]+[(s*.8,a,3.42) for a in((ye,y0) if s>0 else(y0,ye))],WE)
        m.flaeche([(.8,y0,3.42),(.8,ye,3.42),(-.8,ye,3.42),(-.8,y0,3.42)],'#D9D8D2')
        for y,r in((y0,1),(ye,0)):
            if kopf and not r: continue
            P=[(b,y,.28),(b,y,3.15),(.8,y,3.42),(-.8,y,3.42),(-b,y,3.15),(-b,y,.28)]; m.flaeche(P if r else P[::-1],'#3A3F42')
        if kopf:
            Q=[(.28,1.15,1.35,GR),(.75,1.15,1.62,GR),(1.0,1.15,1.7,WE),(1.3,1.12,1.62,GL),(2.45,1.05,1.1,GL),(2.95,1.0,.8,WE),(3.3,.8,.35,WE),(3.42,.8,0,WE)]
            for A,B in zip(Q[:-1],Q[1:]):
                za,wa,ta,c=A; zb,wb,tb,_=B; e=.62
                m.flaeche([(wa*e,ye+ta,za),(-wa*e,ye+ta,za),(-wb*e,ye+tb,zb),(wb*e,ye+tb,zb)],c)
                beide(m,[(wa*1.0 if wa>.9 else .8,ye,za),(wa*.97,ye+ta*.55,za),(wb*.97,ye+tb*.55,zb),(wb*1.0 if wb>.9 else .8,ye,zb)],c if c!=GL else GL); beide(m,[(wa*.97,ye+ta*.55,za),(wa*e,ye+ta,za),(wb*e,ye+tb,zb),(wb*.97,ye+tb*.55,zb)],c)
            V=Rahmen((0,ye+1.66,0),(-1,0)); 
            for s in(1,-1): tafel(m,V,s*.48-.14,s*.48+.14,.82,.97,.05,'#FFF3C8')
            tafel(m,Rahmen((0,ye+1.02,0),(-1,0)),-.55,.55,2.52,2.86,.03,'#111416')
        for y in(y0+1.3,ye-1.2): quader(m,Rahmen((0,y,0),(1,0)),-.95,.95,-.8,.8,.05,.5,'#24282B')
        return m
    return {'Kopf':{'Stein':wagen(9.4,True)},'Mitte':{'Stein':wagen(7.0,False)},'Balg':{'Stein':(lambda m:(quader(m,Rahmen((0,0,0),(1,0)),-1.05,1.05,-.42,.42,.35,3.2,'#3A3F42'),m)[1])(Netz())}}
def requisiten():
    import random; r=random.Random(4); out={}
    m=Netz(); drehkoerper(m,0,0,[(.26,0),(.17,.5),(.14,2.7),(.05,3.6)],7,'#7A5B3E')
    for x,y,z,q,c in((0,0,4.6,1.75,'#6FA653'),(.95,.35,3.9,1.2,'#7FB45F'),(-.85,-.5,4.1,1.3,'#639A4B'),(.1,-.95,4.0,1.1,'#78AE59'),(-.2,.6,5.7,1.15,'#86BD66')): kugel(m,x,y,z,q,c,9,6,.86)
    out['Baum']={'Stein':m}
    m=Netz(); EI='#2C3A3A'; drehkoerper(m,0,0,[(.2,0),(.2,.35),(.11,.5),(.075,.9),(.06,3.6),(.12,3.7),(.05,3.8)],8,EI); drehkoerper(m,0,0,[(.12,3.8),(.23,4.35)],6,'#FFEBB0'); drehkoerper(m,0,0,[(.3,4.35),(.14,4.62),(.05,4.7),(.05,4.85),(0,4.9)],6,EI)
    out['Laterne']={'Stein':m}
    for n,c,d in(('Schirm_hell','#F3EBD6','#E2D6B8'),('Schirm_gruen','#2F6B4F','#245540')):
        m=Netz(); p=[(1.7,-1.7),(1.7,1.7),(-1.7,1.7),(-1.7,-1.7)]
        for i in range(4):
            a,b=p[i],p[(i+1)%4]; m.flaeche([(*a,2.35),(*b,2.35),(0,0,3.05)],c); m.flaeche([(*b,2.35),(*a,2.35),(0,0,3.0)],d); m.flaeche([(*a,2.12),(*b,2.12),(*b,2.35),(*a,2.35)],d); m.flaeche([(*b,2.12),(*a,2.12),(*a,2.35),(*b,2.35)],d)
        drehkoerper(m,0,0,[(.35,0),(.35,.1),(.035,.12),(.035,3.1)],8,'#C9C2B2'); drehkoerper(m,.95,.2,[(.03,0),(.03,.72),(.42,.72),(.42,.76),(0,.76)],10,'#EDE7DA')
        for w in(.4,2.0,3.7,5.2):
            R=Rahmen((.95+.75*math.cos(w),.2+.75*math.sin(w),0),(-math.sin(w),math.cos(w))); quader(m,R,-.21,.21,-.21,.21,.40,.46,'#6B4A33',boden=True); quader(m,R,-.21,.21,.17,.21,.46,.9,'#6B4A33')
            for a in(-.18,.18):
                for b in(-.18,.18): quader(m,R,a-.02,a+.02,b-.02,b+.02,0,.4,'#4A3526')
        out[n]={'Stein':m}
    m=Netz(); drehkoerper(m,0,0,[(0,.06),(.07,.09),(.085,.15),(.06,.21),(0,.235)],8,'#8C96A3'); kugel(m,0,.115,.25,.042,'#5D7A78',7,5); m.flaeche([(.012,.15,.25),(0,.19,.24),(-.012,.15,.25)][::-1],'#E0A24A'); m.flaeche([(.04,-.05,.17),(-.04,-.05,.17),(-.035,-.2,.15),(.035,-.2,.15)][::-1],'#5F6873'); m.flaeche([(.04,-.05,.16),(-.04,-.05,.16),(-.035,-.2,.14),(.035,-.2,.14)],'#5F6873')
    for s in(.03,-.03): drehkoerper(m,s,.01,[(.008,0),(.008,.09)],4,'#D9644A')
    f=Netz(); P=[(0,.06,0),(.24,.02,.0),(.22,-.05,0),(0,-.07,0)]; f.flaeche(P[::-1],'#A9B2BD'); f.flaeche([(x,y,z-.004) for x,y,z in P],'#7C8692')
    out['Taube']={'Stein':m}; out['Fluegel']={'Stein':f}
    return out
print('auto',schreibe_glb(z_+'/fahrzeuge/auto.glb',auto()),'tram',schreibe_glb(z_+'/fahrzeuge/tram.glb',tram()),'requisiten',schreibe_glb(z_+'/requisiten/requisiten.glb',requisiten()))
