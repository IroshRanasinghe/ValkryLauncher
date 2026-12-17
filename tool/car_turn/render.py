"""Makes assets/cars/aqua_photo/grey_turn/: the grey Aqua seen from every 5 degrees.

Builds the car's shape from the outlines of the side, front, rear and top
pictures, one thin slice per pixel row, then wraps the three photos around it.
The four sides themselves are skipped: the app uses the photos for those.

Also makes grey_move/: smaller pictures, one for every degree,
shown only while the car is turning.

    python3 -m venv venv && venv/bin/pip install numpy pillow scipy
    venv/bin/python tool/car_turn/render.py
"""
import os, numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d as G, map_coordinates
from multiprocessing import Pool
HERE=os.path.dirname(os.path.abspath(__file__))
A=HERE+'/../../assets/cars/aqua_photo/'; OUT=A+'grey_turn'; MOVE=A+'grey_move'
SC=2; W,H=1200,474; CX=606.0
def load(n):
    im=Image.open(A+n).convert('RGBA').resize((W*SC,H*SC),Image.LANCZOS)
    a=np.asarray(im).astype(np.float32).copy()
    from scipy.ndimage import distance_transform_edt as edt
    i=edt(a[...,3]<235,return_distances=False,return_indices=True); a[...,:3]=a[i[0],i[1],:3]; return a
side,front,rear=load('grey.webp'),load('grey_front.webp'),load('grey_rear.webp')
def lift(im):
    z=np.arange(H*SC)/SC; src=np.where(z<130,37+(z-28)*(130-37)/(130-28),z)
    ant=z<28; src[ant]=0
    lo=np.clip((src*SC).astype(int),0,H*SC-2); f=(src*SC-lo)[:,None,None]
    o=im[lo]*(1-f)+im[lo+1]*f; o[ant]=0; return o
front,rear=lift(front),lift(rear)
# no light fringe from the old white background
def runs(m):
    d=np.diff(np.r_[0,m.astype(int),0]); return list(zip(np.where(d==1)[0]/SC,np.where(d==-1)[0]/SC))
# ---- widths from front / rear, without the mirrors
def half(im,m0,m1):
    h=np.zeros(H*SC)
    for r in range(H*SC):
        x=np.where(im[r,:,3]>140)[0]
        if len(x): h[r]=(x[-1]-x[0])/2/SC
    a,b=m0*SC,m1*SC; h[a:b]=np.linspace(h[a-1],h[b],b-a)
    return h
Ff,Fr=half(front,130,196),half(rear,128,192)
for F,top in((Ff,31),(Fr,31)):
    F[:top*SC]=F[top*SC+2]
    F[:]=np.r_[G(F[:425*SC],3),np.full(len(F)-425*SC,F[424*SC])]
TUCK=np.interp(np.arange(H*SC)/SC,[372,396],[0,9])
# ---- plan shape of the ends from the top view (front on the left)
t=np.asarray(Image.open(HERE+'/top.png').convert('RGBA'))[:,:,3]>128
ext=np.array([(np.where(c)[0][-1]-np.where(c)[0][0]) if c.any() else 0 for c in t.T],float)
k=1175/len(ext); n=len(ext)
Tf=np.maximum.accumulate(ext[:int(n*.28)]); Tr=np.maximum.accumulate(ext[::-1][:int(n*.28)])
norm=np.median(ext[int(n*.45):int(n*.6)]); Tf=np.minimum(G(Tf/norm,1),1); Tr=np.minimum(G(Tr/norm,1),1)
dt=np.arange(len(Tf))*k
if __name__=='__main__':
    print('norm',norm,'Tf',[(int(d),round(float(v),2)) for d,v in zip(dt[::12],Tf[::12])]); print('Tr',[(int(d),round(float(v),2)) for d,v in zip(dt[::12],Tr[::12])])
tf=lambda d:np.where(d>=dt[-1],1,np.interp(d,dt,Tf)); tr=lambda d:np.where(d>=dt[-1],1,np.interp(d,dt,Tr))
KF=lambda z:np.interp(z,[160,200,240,275,300,430],[2.6,2.4,1.5,1.25,1.5,1.5])
KR=lambda z:np.interp(z,[160,260,300],[2.2,2.0,1.5])
# outer edge of the painted bumper in the front picture (the tyre shows beside it)
BUMP=np.full(H*SC,999.)
for q in range(280*SC,412*SC):
    lum=front[q,:,:3].mean(1); x=np.where((lum>62)&(front[q,:,3]>200))[0]
    if len(x): BUMP[q]=min(600-x[0]/SC,x[-1]/SC-600)-2
BUMP[280*SC:412*SC]=G(BUMP[280*SC:412*SC],6)
# ---- side silhouette per row
WH=[(189.75,380.5),(968.45,380.2)]; WR=91.0
def raw(z):
    m=side[int(z*SC),:,3]>140
    rr=[q for q in runs(m) if q[1]-q[0]>12]
    if z<48: rr=[(max(a,252),b) for a,b in rr if b>260]
    return (rr[0][0],rr[-1][1]) if rr else (np.nan,np.nan)
ENDS=np.array([raw(r/SC) for r in range(H*SC)])
ok=np.where(~np.isnan(ENDS[:396*SC,0]))[0]; r0=ok[0]
# the edges of the outline are a little rough row by row: that shows as a ragged screen pillar
ENDS[r0:396*SC,0]=G(ENDS[r0:396*SC,0],2.5); ENDS[r0+6:430*SC,1]=G(ENDS[r0+6:430*SC,1],5)
# the wiper and the plate recess make steps in the outline, which bend whatever is painted there
for z0,z1 in ((142,194),(222,282)):
    ENDS[z0*SC:z1*SC,0]=np.linspace(ENDS[z0*SC,0],ENDS[z0*SC,0]-2 if z0==222 else ENDS[z1*SC,0],(z1-z0)*SC)
ENDS[268*SC:306*SC,0]=G(np.r_[ENDS[248*SC:326*SC,0]],7)[20*SC:58*SC]
def wheel(i,z):
    cx,cy=WH[i]; h=np.sqrt(max(WR**2-(z-cy)**2,0)); return (cx-h,cx+h,True)
def spans(z):
    a,b=ENDS[int(z*SC)]
    if z<394: return [] if np.isnan(a) else [(a,b,False)]
    if z<412: return [wheel(0,z),(wheel(0,z)[1],b,False)]
    w=[wheel(i,z) for i in(0,1) if abs(z-WH[i][1])<WR]
    if z<428: return w+[(300,860,None),(1062,b,False)]
    return w
# ---- door mirror painted on the side photo: take it out of the door, keep it for the 3D mirror
from PIL import ImageDraw,ImageFilter
def poly(pts,soft=.8,off=(0,0)):
    m=Image.new('L',(W*SC*2,H*SC*2)); ImageDraw.Draw(m).polygon([((x+off[0])*SC*2,(y+off[1])*SC*2) for x,y in pts],fill=255)
    return np.asarray(m.resize((W*SC,H*SC),Image.LANCZOS).filter(ImageFilter.GaussianBlur(soft*SC/2))).astype(np.float32)/255
sdoor=side.copy()
_m=poly([(745,158),(754,153),(768,151),(775,149),(790,148),(803,150),(812,155),(820,164),(823,175),(822,185),(834,187),(834,193),(826,197),(800,200),(755,195),(747,186),(744,170)])[...,None]
_y,_x=np.mgrid[0:H*SC,0:W*SC].astype(np.float32)
_fill=np.stack([map_coordinates(side[...,q],[_y-(_x-712*SC)*.065,np.full_like(_x,712*SC)],order=1,mode='nearest') for q in range(4)],-1)
_bar=poly([(773,138),(785,140),(797,190),(785,190)])[...,None]; _fill=_fill*(1-_bar)+np.array([17,21,21,255.])*_bar
sdoor=sdoor*(1-_m)+_fill*_m
# each door mirror is one flat picture that always faces us: side, front or rear
def cut(im,pts,box):
    a=im.copy(); a[...,3]=np.minimum(a[...,3],255*poly(pts,.6)); x0,y0,x1,y1=[q*SC for q in box]; a=a[y0:y1,x0:x1]; a[...,:3]*=a[...,3:]/255; return a
MS=cut(side,[(759,168),(762,160),(768,155),(778,152),(790,151),(803,153),(811,157),(816,163),(819,172),(819,187),(808,189),(790,186),(770,184),(760,183),(758,178)],(756,148,822,191))
raw_front,raw_rear=[load(n) for n in ('grey_front.webp','grey_rear.webp')]
MF=cut(raw_front,[(312,134),(376,134),(377,171),(381,173),(376,187),(372,190),(312,190)],(314,136,382,190))
MR=cut(raw_rear,[(334,130),(392,130),(392,158),(386,166),(374,179),(334,181)],(336,130,393,181))
def warp(t,w,h,flip):
    if flip: t=t[:,::-1]
    yy,xx=np.mgrid[0:h,0:w]; return np.stack([map_coordinates(t[...,q],[(yy+.5)*t.shape[0]/h-.5,(xx+.5)*t.shape[1]/w-.5],order=1,mode='nearest') for q in range(4)],-1)
def mirrors(img,zb,deg):
    t=np.radians(deg); c,s=np.cos(t),np.sin(t); e=abs(s)
    end,ym,hy,top,bot=(MF,252.,34.,136,190) if s>=0 else (MR,235.5,28.5,130,181)
    for q in (1,-1):
        k=np.clip((e-(.45 if s>=0 else .3)+.1)/.2,0,1); k=k*k*(3-2*k)
        if q*c<0: k=1.
        cx=(789-CX)*c-q*ym*s+600; hw=33*abs(c)+hy*e; z0=148+(top-148)*e; z1=191+(bot-191)*e
        a=int(round((cx-hw)*SC)); w=int(round(2*hw*SC)); y=int(round(z0*SC)); h=int(round((z1-z0)*SC))
        S=warp(end,w,h,(q==-1) if s>=0 else (q==1))*k
        if k<1: S=S+warp(MS,w,h,c<0)*(1-k)
        dep=(789-CX)*s+q*ym*c+12; A=S[...,3:]/255*(zb[y:y+h,a:a+w,None]<dep)
        D=img[y:y+h,a:a+w]; pre=D[...,:3]*D[...,3:]/255; al=A+(D[...,3:]/255)*(1-A)
        rgb=S[...,:3]*(A>0)+pre*(1-A); D[...,:3]=np.where(al>0,rgb/np.maximum(al,1e-6),0); D[...,3:]=al*255
MIR={}
# each wheel is one flat disc; the body is pushed in behind it
Y0=(Ff[430*SC]+Fr[430*SC])/2-7
def disc(i,z,r=WR):
    cx,cy=WH[i]; h=r*r-(z-cy)**2; return (cx-h**.5,cx+h**.5) if h>0 else None
def samp(im,x,r):
    x=np.clip(x*SC,0,W*SC-1.01); i=x.astype(int); f=(x-i)[:,None]
    return im[r,i]*(1-f)+im[r,i+1]*f
def inside(im,r,pad=2.5):
    x=np.where(im[r,:,3]>240)[0]
    return (x[0]/SC+pad,x[-1]/SC-pad) if len(x)>8 else None
gain=None
def dense(P,step=.3):
    d=np.hypot(*np.diff(P,axis=0).T); s=np.r_[0,np.cumsum(d)]; q=np.arange(0,s[-1],step)
    return np.c_[np.interp(q,s,P[:,0]),np.interp(q,s,P[:,1])]
def normals(P,sm):
    T=np.c_[G(P[:,0],sm,mode='wrap'),G(P[:,1],sm,mode='wrap')]; d=np.roll(T,-1,0)-np.roll(T,1,0)
    l=np.hypot(*d.T)+1e-9; return np.c_[-d[:,1],d[:,0]]/l[:,None]
def build(r):
    """Coloured contour points of one row: x,y,nx,ny,rgb"""
    z=r/SC; out=[]; sf,sr,ss=inside(front,r,6),inside(rear,r,6),inside(sdoor,r)
    if 128<=z<=196: # leave the mirrors out of the body
        sf=(600-Ff[r]+6,600+Ff[r]-6); sr=(600-Fr[r]+6,600+Fr[r]-6)
    for a,b,wheel in spans(z):
        if b-a<3: continue
        if wheel is None: # dark floor between the wheels
            y=Ff[r]*.80; P=np.array([(a,y),(a,-y),(b,-y),(b,y),(a,y)],float)[::-1]
            P=dense(P); out.append(np.c_[P,normals(P,2),np.full((len(P),3),14.)]); continue
        if wheel:
            yo=Y0; sh=9*(1-np.sqrt(max(1-(max(z-452,0)/19.5)**2,0))); yi=yo-64+sh; yo-=sh; q=int(np.clip(r,434*SC,462*SC))
            for s in(1,-1):
                y0,y1=sorted((s*yi,s*yo)); P=dense(np.array([(a,y0),(b,y0),(b,y1),(a,y1),(a,y0)],float))
                N=-normals(P,2)*1
                cen=P-P.mean(0); flip=np.sign((N*cen).sum(1).mean()); N*=flip
                c=samp(sdoor,np.clip(P[:,0],a+1.5,b-1.5),r)[:,:3]; ws=(np.abs(N[:,1])>.7)[:,None]
                yy=np.clip(np.abs(P[:,1]),yi+3,yo-3)*np.sign(P[:,1])
                ya=np.clip(np.abs(yy)+5,190,250)*np.sign(yy)
                cf=samp(front,600-ya,q)[:,:3]; cr=samp(rear,600+ya,q)[:,:3]
                inner=(N[:,1]*s<-.5)[:,None]
                out.append(np.c_[P,N,np.where(inner,16.,np.where(ws,c,np.where(N[:,:1]>0,cf,cr)))])
            continue
        x=np.unique(np.r_[np.linspace(a,min(a+60,(a+b)/2),200),np.linspace(a,b,700),np.linspace(max(b-60,(a+b)/2),b,200)])
        f=np.clip((x-a)/max(b-a,1),0,1); F=Fr[r]*(1-f)+Ff[r]*f-TUCK[r]
        y=F*np.minimum(tf((b-x)*KF(z)),tr((x-a)*KR(z)))
        P=np.r_[np.c_[x,y],np.c_[x[::-1],-y[::-1]],[[x[0],y[0]]]]
        P=dense(P); N=normals(P,14); N*=np.sign((N*(P-P.mean(0))).sum(1).mean())
        roofz=0
        ws=np.abs(N[:,1])**5; wf=np.clip(N[:,0],0,1)**5; wr=np.clip(-N[:,0],0,1)**5
        roof=np.clip((z-46)/10,0,1) # the edge of the roof is cleaner in the side photo
        up=3.5 if z>285 else 1.6
        tot=np.c_[ws+1e-5,wf*up+1e-5,wr*1.6+1e-5];
        cs=samp(sdoor,np.clip(P[:,0],*ss),r)[:,:3] if ss else 20
        lim=min(BUMP[r],999); yf=np.clip(P[:,1]*(Ff[r]-4)/max(Ff[r],5),-lim,lim)
        cf=samp(front,600-yf,r)[:,:3] if sf else cs
        cr=samp(rear,600+P[:,1]*(Fr[r]-4)/max(Fr[r],5),r)[:,:3] if sr else cs
        if z>=393: cr=np.full_like(cs,15.)
        for i in (0,1):
            d=disc(i,z,93)
            if d is None or (z>=394 and i==0): continue
            m=(P[:,0]>d[0])&(P[:,0]<d[1])
            for e in d:   # inner wall of the wheel arch
                for q in (1,-1):
                    k=np.where(P[:,1]*q>0)[0]
                    if not len(k): continue
                    k=k[np.argmin(np.abs(P[k,0]-e))]; w=np.arange(Y0-3,abs(P[k,1]),.3)
                    if len(w): out.append(np.c_[np.full(len(w),e),w*q,np.zeros(len(w)),np.full(len(w),float(q)),np.full((len(w),3),12.)])
            P[m,1]=np.clip(P[m,1],-Y0+3,Y0-3); cs=cs.copy(); cs[m]=14; tot[m]=(1,1e-5,1e-5)
            d=disc(i,z)
            if d is None: continue
            x=np.arange(d[0],d[1],.3)
            for q in (1,-1):
                D=np.c_[x,np.full(len(x),q*Y0)]; col=samp(side,np.clip(x,d[0]+1,d[1]-1),r)[:,:3]
                out.append(np.c_[D,np.zeros(len(x)),np.full(len(x),float(q)),col])
        out.append(np.c_[P,N,cs,cf,cr,tot])
    return [p if p.shape[1]==16 else np.c_[p,p[:,4:7],p[:,4:7],np.ones((len(p),1)),np.zeros((len(p),2))] for p in out]
ROWS=None
def rows():
    global ROWS
    if ROWS is None: ROWS=[build(r) for r in range(H*SC)]
    return ROWS
def render(deg):
    R=rows(); t=np.radians(deg); c,s=np.cos(t),np.sin(t); img=np.zeros((H*SC,W*SC,4),np.float32); zb=np.full((H*SC,W*SC),-1e9,np.float32)
    for r,parts in enumerate(R):
        if not parts: continue
        Q=np.concatenate(parts); vis=Q[:,2]*s+Q[:,3]*c>0.0; Q=Q[vis]
        u=(Q[:,0]-CX)*c-Q[:,1]*s+600; dep=(Q[:,0]-CX)*s+Q[:,1]*c
        v=np.array([abs(c),max(s,0),max(-s,0)])**2
        w=(Q[:,13:16]*v)**2.2+1e-30; w/=w.sum(1,keepdims=True)
        col=Q[:,4:7]*w[:,:1]+Q[:,7:10]*w[:,1:2]+Q[:,10:13]*w[:,2:]
        o=np.argsort(dep,kind='stable'); i=np.clip((u[o]*SC).astype(int),0,W*SC-1)
        img[r,i,:3]=col[o]; img[r,i,3]=255; zb[r,i]=dep[o]
    mirrors(img,zb,deg)
    # antenna: a thin rod on the centre line
    p=lambda x,z:((x-CX)*c+600,z)
    (x0,z0),(x1,z1)=p(241,46),p(209,1)
    for q in np.linspace(0,1,400):
        x,z=x0+(x1-x0)*q,z0+(z1-z0)*q; w=2.4-1.2*q
        a,b=int((x-w)*SC),int((x+w)*SC)+1; rr=int(z*SC); m=img[rr,a:b,3]==0
        img[rr,a:b][m]=(28,28,30,255)
    pm=img.copy(); pm[...,:3]*=pm[...,3:]/255
    im=pm.reshape(H,SC,W,SC,4).mean((1,3)); al=im[...,3:]; im[...,:3]=np.where(al>0,im[...,:3]*255/np.maximum(al,1),0)
    return Image.fromarray(np.clip(im,0,255).astype(np.uint8),'RGBA')
def job(deg):
    im=render(deg)
    if deg%5==0 and deg%90: im.save(f'{OUT}/{deg:03d}.webp',quality=86)
    # smaller ones for while it moves
    im.convert('RGBa').resize((560,221),Image.LANCZOS).convert('RGBA').save(f'{MOVE}/{deg:03d}.webp',quality=65,alpha_quality=80,method=6)
if __name__=='__main__':
    for d in (OUT,MOVE): os.makedirs(d,exist_ok=True)
    with Pool(8) as p: p.map(job,range(360),chunksize=4)
