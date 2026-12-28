"""Kleiner Mesh-Baukasten: sammelt Flaechen (x=Ost, y=Nord, z=oben) und schreibt sie als .glb."""
import json, math, struct
import numpy as np

def hexrgb(h): h=h.lstrip('#'); return tuple(int(h[i:i+2],16)/255 for i in (0,2,4))

class Netz:
    def __init__(s): s.v=[];s.n=[];s.u=[];s.w=[];s.c=[];s.i=[];s.x={}  # x = vier weitere Zahlen je Ecke (CUSTOM0), nur wo es sie braucht
    def flaeche(s,P,col,uv=None,uv2=(0.,0.),n=None,a=1.0,mehr=None):
        """Konvexes Vieleck, von aussen gesehen gegen den Uhrzeigersinn. mehr = CUSTOM0, für alle Ecken gleich oder eine Liste.
        n = Normale, für runde Körper eine Liste mit einer je Ecke."""
        P=[np.asarray(p,float) for p in P]
        if n is None:
            n=np.zeros(3)
            for k in range(1,len(P)-1): n=n+np.cross(P[k]-P[0],P[k+1]-P[0])
            l=np.linalg.norm(n)
            if l<1e-9: return
            n=n/l
        if isinstance(col,str):
            if len(col)==9: a=int(col[7:],16)/255  # siehe Stoffe in blech.py
            col=hexrgb(col)
        b=len(s.v); je=isinstance(n,list)
        for k,p in enumerate(P):
            q=n[k] if je else n
            s.v.append((p[0],p[2],-p[1])); s.n.append((q[0],q[2],-q[1]))
            s.u.append(uv[k] if uv else (0.,0.)); s.w.append(uv2); s.c.append((*col[:3],a))
            if mehr: s.x[b+k]=mehr[k] if isinstance(mehr,list) else mehr
        for k in range(1,len(P)-1): s.i+= [b,b+k,b+k+1]
    def plus(s,o):
        b=len(s.v); s.v+=o.v;s.n+=o.n;s.u+=o.u;s.w+=o.w;s.c+=o.c; s.i+=[b+k for k in o.i]; s.x.update({b+k:q for k,q in o.x.items()})
    def leer(s): return not s.i

class Rahmen:
    """Lokales Koordinatensystem: u entlang der Fassade, n nach aussen, z oben."""
    def __init__(s,o,u):
        u=np.array([u[0],u[1],0.]); u/=np.linalg.norm(u)
        s.o=np.array([o[0],o[1],o[2] if len(o)>2 else 0.]); s.u=u; s.n=np.array([u[1],-u[0],0.])
    def p(s,u,n,z): return s.o+s.u*u+s.n*n+np.array([0,0,z])

def quader(m,R,u0,u1,n0,n1,z0,z1,col,a=1.0,boden=False,deckel=True):
    p=R.p
    m.flaeche([p(u0,n1,z0),p(u1,n1,z0),p(u1,n1,z1),p(u0,n1,z1)],col,a=a)
    m.flaeche([p(u1,n0,z0),p(u0,n0,z0),p(u0,n0,z1),p(u1,n0,z1)],col,a=a)
    m.flaeche([p(u1,n1,z0),p(u1,n0,z0),p(u1,n0,z1),p(u1,n1,z1)],col,a=a)
    m.flaeche([p(u0,n0,z0),p(u0,n1,z0),p(u0,n1,z1),p(u0,n0,z1)],col,a=a)
    if deckel: m.flaeche([p(u0,n1,z1),p(u1,n1,z1),p(u1,n0,z1),p(u0,n0,z1)],col,a=a)
    if boden: m.flaeche([p(u0,n0,z0),p(u1,n0,z0),p(u1,n1,z0),p(u0,n1,z0)],col,a=a)

def tafel(m,R,u0,u1,z0,z1,n,col,a=1.0):
    p=R.p; m.flaeche([p(u0,n,z0),p(u1,n,z0),p(u1,n,z1),p(u0,n,z1)],col,a=a)

def bogen(m,R,uc,b,z0,z1,n,col,seg=8,a=1.0):
    """Rechteck mit Rundbogen oben."""
    r=b/2; P=[R.p(uc-r,n,z0),R.p(uc+r,n,z0)]
    for k in range(seg+1):
        t=math.pi*k/seg; P.append(R.p(uc+r*math.cos(t),n,z1-r+r*math.sin(t)))
    m.flaeche(P,col,a=a)

def spitzbogen(m,R,uc,b,z0,z1,n,col):
    r=b/2; h=b*0.95
    P=[R.p(uc-r,n,z0),R.p(uc+r,n,z0)]
    for k in range(5): t=k/5; P.append(R.p(uc+r*(1-t**1.7),n,z1-h+h*t))
    P.append(R.p(uc,n,z1))
    for k in range(4,-1,-1): t=k/5; P.append(R.p(uc-r*(1-t**1.7),n,z1-h+h*t))
    m.flaeche(P,col)

def scheibe(m,R,uc,zc,r,n,col,seg=20,ro=None):
    m.flaeche([R.p(uc+r*math.cos(2*math.pi*k/seg),n,zc+(ro or r)*math.sin(2*math.pi*k/seg)) for k in range(seg)],col)

RUND=10  # ab so vielen Seiten ist ein Drehkörper rund gemeint, darunter eckig wie ein achteckiger Turm
def drehkoerper(m,cx,cy,profil,seg,col,dreh=0.,cols=None,weich=40.):
    """profil = [(radius,z),...] von unten nach oben. weich = Knicke im Profil bis zu so viel Grad werden rund."""
    w=[dreh+2*math.pi*k/seg for k in range(seg+1)]; l=len(profil)-1
    lage=[math.atan2(-(profil[j+1][0]-profil[j][0]),profil[j+1][1]-profil[j][1]) for j in range(l)]  # Neigung der Normale jedes Stücks nach oben
    def naht(j,i):  # an der Kante zum Nachbarstück i mitteln, wenn der Knick klein ist
        if not 0<=i<l: return lage[j]
        d=(lage[i]-lage[j]+math.pi)%(2*math.pi)-math.pi
        return lage[j]+(d/2 if abs(d)<math.radians(weich) else 0.)
    for j in range(l):
        (r0,z0),(r1,z1)=profil[j],profil[j+1]; c=cols[j] if cols else col
        for k in range(seg):
            a,b=w[k],w[k+1]
            P=[(cx+r0*math.cos(a),cy+r0*math.sin(a),z0),(cx+r0*math.cos(b),cy+r0*math.sin(b),z0),(cx+r1*math.cos(b),cy+r1*math.sin(b),z1),(cx+r1*math.cos(a),cy+r1*math.sin(a),z1)]
            n=[(math.cos(q)*math.cos(h),math.sin(q)*math.cos(h),math.sin(h)) for q,h in ((a,naht(j,j-1)),(b,naht(j,j-1)),(b,naht(j,j+1)),(a,naht(j,j+1)))] if seg>=RUND else None
            i=[0,2,3] if r0<1e-4 else [0,1,2] if r1<1e-4 else [0,1,2,3]
            m.flaeche([P[x] for x in i],c,n=n and [n[x] for x in i])

def kugel(m,cx,cy,cz,r,col,seg=10,ring=6,sz=1.):
    seg,ring=max(seg,RUND),max(ring,6)
    drehkoerper(m,cx,cy,[(max(0.,r*math.sin(math.pi*k/ring)),cz-r*sz*math.cos(math.pi*k/ring)) for k in range(ring+1)],seg,col)

def uhr(m,R,u,z,r,n,blatt='#23262B',ziffer='#E2A52C'):
    scheibe(m,R,u,z,r*1.12,n,ziffer); scheibe(m,R,u,z,r,n+.04,blatt)
    for k in range(12):
        a=math.pi*k/6; x,y=math.cos(a),math.sin(a); q=[(.74,-.05),(.93,-.05),(.93,.05),(.74,.05)]; m.flaeche([R.p(u+r*(i*x-j*y),n+.08,z+r*(i*y+j*x)) for i,j in q],ziffer)
    for a,l,b in((math.radians(60),.5,.06),(math.radians(-35),.72,.045)):
        x,y=math.cos(a),math.sin(a); m.flaeche([R.p(u+r*(i*x-j*y),n+.1,z+r*(i*y+j*x)) for i,j in((-.1,-b),(l,-b),(l,b),(-.1,b))],ziffer)

def schreibe_glb(pfad,netze,raster=200,hoehe=0.,marken=False):
    """netze = {knotenname: {materialname: Netz}}; Ecken, die auf 1/raster m und in allem anderen gleich sind, werden eine.
    hoehe = Höhe über dem Rathausplatz, falls sie feststeht. Sonst stellt city.gd das Modell auf das Gelände.
    marken = in UV2 stehen Kennzeichen zwischen 0 und 1, auch ohne UV (Türen, siehe autos.py)."""
    bin_=bytearray(); views=[];acc=[];meshes=[];nodes=[];mats=[];mi={}
    def add(arr,ct,typ,ziel,norm=False,mm=False):
        while len(bin_)%4: bin_.append(0)
        views.append({'buffer':0,'byteOffset':len(bin_),'byteLength':arr.nbytes,'target':ziel}); bin_.extend(arr.tobytes())
        d={'bufferView':len(views)-1,'componentType':ct,'count':len(arr),'type':typ}
        if norm: d['normalized']=True
        if mm: d['min']=[float(x) for x in arr.min(0)]; d['max']=[float(x) for x in arr.max(0)]
        acc.append(d); return len(acc)-1
    for name,teile in netze.items():
        prim=[]
        for mat,n in teile.items():
            if n.leer(): continue
            if mat not in mi: mi[mat]=len(mats); mats.append({'name':mat,'pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':1}})
            v=np.array(n.v,np.float32);no=np.array(n.n,np.float32);u=np.array(n.u,np.float32);w=np.array(n.w,np.float32);c=np.clip(np.array(n.c)*255+.5,0,255).astype(np.uint8)
            # gleiche Ecken zusammenfassen
            x=np.zeros((len(v),4),np.float32)
            if n.x: x[list(n.x)]=list(n.x.values())
            k=np.concatenate([np.round(v*raster),np.round(no*100),np.round(u*100),np.round(w*100),np.round(x*1000),c],1).astype(np.int32)
            _,erst,inv=np.unique(k,axis=0,return_index=True,return_inverse=True); ix=inv.reshape(-1)[np.array(n.i)].astype(np.uint32)
            at={'POSITION':add(v[erst],5126,'VEC3',34962,mm=True),'NORMAL':add(no[erst],5126,'VEC3',34962),'COLOR_0':add(c[erst],5121,'VEC4',34962,norm=True)}
            if np.abs(u).max()>0: at['TEXCOORD_0']=add(u[erst],5126,'VEC2',34962); at['TEXCOORD_1']=add(w[erst],5126,'VEC2',34962)
            elif marken and np.abs(w).max()>0:
                assert w.min()>=0 and w.max()<=1,'Kennzeichen in UV2 außerhalb von 0 bis 1'
                # halb so groß, und UV zeigt auf dasselbe, weil glTF keine Lücke erlaubt
                at['TEXCOORD_0']=at['TEXCOORD_1']=add(np.round(w[erst]*65535).astype(np.uint16),5123,'VEC2',34962,True)
            if n.x: at['TEXCOORD_2']=add(x[erst][:,:2].copy(),5126,'VEC2',34962); at['TEXCOORD_3']=add(x[erst][:,2:].copy(),5126,'VEC2',34962)
            prim.append({'attributes':at,'indices':add(ix,5125,'SCALAR',34963),'material':mi[mat]})
        if prim: meshes.append({'name':name,'primitives':prim}); nodes.append({'name':name,'mesh':len(meshes)-1,**({'translation':[0,hoehe,0]} if hoehe else {})})
    g={'asset':{'version':'2.0','generator':'augsburg-spiel'},'scene':0,'scenes':[{'nodes':list(range(len(nodes)))}],'nodes':nodes,'meshes':meshes,'materials':mats,'accessors':acc,'bufferViews':views,'buffers':[{'byteLength':len(bin_)}]}
    j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4); bin_+=b'\0'*(-len(bin_)%4)
    with open(pfad,'wb') as f:
        f.write(struct.pack('<III',0x46546C67,2,28+len(j)+len(bin_))); f.write(struct.pack('<II',len(j),0x4E4F534A)); f.write(j); f.write(struct.pack('<II',len(bin_),0x004E4942)); f.write(bin_)
    return sum(len(n.i)//3 for t in netze.values() for n in t.values())
