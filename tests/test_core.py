"""re3dump with simulated games: TDB 70 (RE2 and RE3) and TDB 71 (RE4)."""
import struct, subprocess, tempfile, os
P=struct.pack; H=os.path.dirname(os.path.abspath(__file__)); EXE=os.path.join(H,'..','build','re3dump_pc')
def build70(ns, enc=False):
    pool=bytearray(b"\0"); off={}
    def s(x):
        if x not in off: off[x]=len(pool); pool.extend(x.encode()+b"\0")
        return off[x]
    # name, namespace, parent, container, [(method, params, return)], [(field, type)]
    T=[("","",0,0,[],[]),("Object","System",0,0,[("ToString",[],1)],[]),("InputSystem",ns,1,0,[("update",[],1),("getPad",[4],1)],[("_Pad",4),("_Mode",4)]),
       ("Nested","",2,2,[],[]),("Int32","System",1,0,[],[]),("RuntimeType","System",1,0,[],[])]+[("T%d"%i,"fill",1,0,[],[]) for i in range(1500)]
    M=[("",[],0)];F=[("",0)];ti=ty=b"";by=bytearray(16);me=mi=b"";pa=b"".join(P("<HHII",0,0,0,i) for i in range(6))
    for i,(n,ns,p,d,ms,fs) in enumerate(T):
        m0,f0=(len(M) if ms else 0),(len(F) if fs else 0);M+=ms;F+=fs
        ti+=P("<IIIIBBHIhHHHQQ",s(n),s(ns),0,0,0,0,len(ms),len(fs),0,0,0,0,0,0)
        ty+=P("<QQ4I4I",i|p<<18|d<<36,i<<36,0,0x20,0,0,0,0,m0,f0).ljust(0x50,b"\0")
    for i,(n,ps,r) in enumerate(M):
        me+=P("<QQ",i<<18|len(by)<<38,0); mi+=P("<HhHHI",0,0,0,0,s(n)); by+=P("<HHI",len(ps),0,r)+b"".join(P("<I",x) for x in ps)
    fe=b"".join(P("<Q",i<<18) for i in range(len(F))); fi=b"".join(P("<HHII",0,0,t,s(n)|3<<30) for n,t in F)
    t=0x100; img=bytearray(0x300); img[t:t+8]=b"TDB\0"+P("<I",70)
    for o,v in ((0xC,len(T)),(0x10,len(M)),(0x14,len(F)),(0x18,len(T)),(0x1C,len(F)),(0x20,len(M)),(0x30,6),(0x50,len(pool)),(0x54,len(by))): img[t+o:t+o+4]=P("<I",v)
    for o,b in ((0x60,ty),(0x68,ti),(0x70,me),(0x78,mi),(0x80,fe),(0x88,fi),(0xA8,pa),(0xD0,pool),(0xD8,by)):
        while len(img)%16: img.append(0)
        img[t+o:t+o+8]=P("<Q",len(img)-t); img.extend(b)
    eh=bytearray(64);eh[:4]=b"\x7fELF";eh[0x20:0x28]=P("<Q",64);eh[0x36:0x3A]=P("<HH",56,1)
    sh=bytearray(0x20);sh[:4]=b"\x54\x14\xf5\xee";sh[0x18:0x1A]=P("<H",1)
    return (bytes(sh)+P("<4Q",0x800|(2 if enc else 0),0x1000,len(img),len(img))+bytes(eh)+P("<IIQQQQQQ",1,4,0,0x4000,0,len(img),len(img),16)).ljust(0x1000,b"\0")+img
def build71(ns="chainsaw", enc=False):
    pool=bytearray(b"\0"); off={}
    def s(x):
        if x not in off: off[x]=len(pool); pool.extend(x.encode()+b"\0")
        return off[x]
    BIG=300000                                   # forces all 19 bits to be used
    T=[("","",0,0,[],[],0),("Object","System",0,0,[("ToString",[],1)],[],0),("InputSystem",ns,1,0,[("update",[],1),("getPad",[4],1)],[("_Pad",4,0x10),("_Mode",BIG,0x18)],0),
       ("Nested","",2,2,[],[],0),("Int32","System",1,0,[],[],0),("RuntimeType","System",1,0,[],[],0),("List`1","System",1,0,[],[],1),("CharacterManager",ns,1,0,[],[],0)]
    T+=[("T","fill",1,0,[],[],0)]*(BIG-len(T))+[("High",ns,1,0,[("far",[BIG],BIG)],[("_x",4,0x3FFFFF0)],0)]
    M=[("",[],0)];F=[("",0,0)];ti=[];ty=[];by=bytearray(16);g=len(by);by+=P("<II",5|1<<19,BIG);cache={}
    for i,(n,nn,p,d,ms,fs,gen) in enumerate(T):
        m0,f0=(len(M) if ms else 0),(len(F) if fs else 0);M+=ms;F+=fs
        k=(n,nn,len(ms),len(fs))
        if k not in cache: cache[k]=len(ti);ti.append(P("<IIIIQHHHxx",s(n),s(nn),0,0,len(fs)<<33,len(ms),0,0).ljust(0x30,b"\0"))
        ty.append(P("<QQIIIIQIIQQQ",i|p<<19|d<<38,cache[k]<<38,0,0x20,0,0,m0<<22|f0<<44,0,1<<26,(g<<26 if gen else 0),0,0))
    tps=sorted({t for _,a,r in M for t in a+[r]}|{0});pid={t:i for i,t in enumerate(tps)}
    pa=b"".join(P("<HHII",0,0,0,t) for t in tps);me=mi=b""
    for i,(n,ps,r) in enumerate(M):
        o=len(by); me+=P("<IIi",(i and next(j for j,x in enumerate(T) if any(m is M[i] for m in x[4])))|(o&0x1FFF)<<19,i|(o>>13)<<19,-0x1000*i)
        mi+=P("<HhHHI",0,0,0,0,s(n)); by+=P("<HHI",len(ps),0,pid[r])+b"".join(P("<I",pid[x]) for x in ps)
    fe=b"".join(P("<Q",(i and next(j for j,x in enumerate(T) if any(f is F[i] for f in x[5])))|i<<19|t<<38) for i,(n,t,o) in enumerate(F))
    fi=b"".join(P("<HHII",0,0x10<<1,o,s(n)|15<<28) for n,t,o in F)
    t=0x100; img=bytearray(0x300); img[t:t+8]=b"TDB\0"+P("<I",71)
    for o,v in ((0xC,len(T)),(0x10,len(M)),(0x14,len(F)),(0x18,len(ti)),(0x1C,len(F)),(0x20,len(M)),(0x30,len(tps)),(0x50,len(pool)),(0x54,len(by))): img[t+o:t+o+4]=P("<I",v)
    for o,b in ((0x60,b"".join(ty)),(0x68,b"".join(ti)),(0x70,me),(0x78,mi),(0x80,fe),(0x88,fi),(0xA8,pa),(0xD0,bytes(pool)+bytes(20000)),(0xD8,by)):
        while len(img)%16: img.append(0)
        img[t+o:t+o+8]=P("<Q",len(img)-t); img.extend(b)
    img[t+0x50:t+0x54]=P("<I",len(pool)+20000)
    code=bytes(range(256))*16*4                           # segment 0: code, must never be read
    eh=bytearray(64);eh[:4]=b"\x7fELF";eh[0x20:0x28]=P("<Q",64);eh[0x36:0x3A]=P("<HH",56,2)
    sh=bytearray(0x20);sh[:4]=b"\x54\x14\xf5\xee";sh[0x18:0x1A]=P("<H",2); e=2 if enc else 0
    hdr=bytes(sh)+P("<4Q",0x800|e,0x1000,0x4000,0x4000)+P("<4Q",0x800|e|1<<20,0x5000,len(img),len(img))+bytes(eh)
    hdr+=P("<IIQQQQQQ",1,1,0,0,0,0x4000,0x4000,16)+P("<IIQQQQQQ",1,6,0x4000,0x4000,0,len(img),len(img),16)
    return hdr.ljust(0x1000,b"\0")+code+bytes(img)

def two(blob):
    """Puts a code segment first: the reader never touches code, and the TDB is in the data segment."""
    img=blob[0x1000:].ljust(0x200000,b"\0"); code=bytes(0x4000)
    eh=bytearray(64);eh[:4]=b"\x7fELF";eh[0x20:0x28]=P("<Q",64);eh[0x36:0x3A]=P("<HH",56,2)
    sh=bytearray(0x20);sh[:4]=b"\x54\x14\xf5\xee";sh[0x18:0x1A]=P("<H",2)
    h=bytes(sh)+P("<4Q",0x800,0x1000,0x4000,0x4000)+P("<4Q",0x800|1<<20,0x5000,len(img),len(img))+bytes(eh)
    h+=P("<IIQQQQQQ",1,1,0,0,0,0x4000,0x4000,16)+P("<IIQQQQQQ",1,6,0x4000,0x4000,0,len(img),len(img),16)
    return h.ljust(0x1000,b"\0")+code+img
ok=True
with tempfile.TemporaryDirectory() as d:
    def run(n,blob,rc,txts,**e):
        global ok
        env={**os.environ,"OUT":d,**e}; env.pop("EBOOT",None)
        if blob: open(d+"/e.bin","wb").write(blob); env["EBOOT"]=d+"/e.bin"
        r=subprocess.run([EXE],capture_output=True,text=True,env=env)
        g=r.returncode==rc and all(t in r.stdout for t in txts); ok&=g; print("OK " if g else "FAIL",n)
        if not g: print(r.returncode,r.stdout[-2500:],r.stderr[-1500:])
    for v,b in ((70,lambda n:two(build70(n))),(71,build71)):
        re3=b("offline")
        for n,e in (("direct",{}),("no base",{"NOBASE":"1"}),("absolute pointers",{"ABSOLUTE":"1"})):
            run("TDB %d RE3, %s"%(v,n),re3,0,["RESULT: OK","done"],**e)
        f=open(d+"/tdb_live.bin","rb").read(); g=f[:8]==b"RE2VIVA1" and f[64:67]==b"TDB"; ok&=g; print("OK " if g else "FAIL","  snapshot")
        run("TDB %d, RE2 running"%v,b("app.ropeway"),1,["looks like RE2"])
        run("TDB %d, RE4 running"%v,b("chainsaw"),1,["looks like RE4"])
    old=bytearray(two(build70("offline"))); i=old.index(b"TDB\0"); old[i+4]=67
    run("TDB 67 is reported",bytes(old),1,["version 67 (discarded)"])
    run("no game",None,1,["not found"])
    for n,f in (("core, eboot",d+"/e.bin"),("core, snapshot",d+"/tdb_live.bin")):
        if n=="core, eboot": open(f,"wb").write(build70("offline"))
        else: run("TDB 70 RE3, once more",two(build70("offline")),0,["RESULT: OK"])
        r=subprocess.run([H+"/../re3host","-n","3","-d",d,"-o",d+"/o.txt",f,H+"/core.lua"],capture_output=True,text=True)
        g=r.returncode==0 and "ALL GOOD" in r.stdout; ok&=g; print("OK " if g else "FAIL",n)
        if not g: print(r.returncode,r.stdout[-2500:],r.stderr[-1500:])
raise SystemExit(not ok)
