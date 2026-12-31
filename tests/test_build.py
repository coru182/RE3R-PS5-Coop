"""payload/find_build.h with a pretend eboot.bin: every piece is put somewhere, and it has to say that it is there. No game files."""
import os, random, re, struct, subprocess, tempfile
from fake_tdb import image70
P=struct.pack; H=os.path.dirname(os.path.abspath(__file__)); EXE=os.path.join(H,"..","build","re3build")
src=open(os.path.join(H,"..","payload","find_build.h")).read()
SIGN=[(f,d,s.split()) for f,d,s in re.findall(r'\{(?:offsetof\(Build, (\w+)\)|0), (?:offsetof\(Build, (\w+)\)|0), "([^"]+)"\}',src)]
WRAP=re.search(r'WRAPPERS_ARE\[\] = "([^"]+)"',src)[1].split()
assert len(SIGN)==10
HEAD=bytes.fromhex("554889E541574156"); BASE=0x880000000; PAGE=0x4000
CODE,CONST,RELRO,DATA=0,0x80000,0x90000,0x94000                      # where each part goes in memory
OTHER=[("GUIMaster","offline.gui",1,0,[("update",[],1)],[]),("MainFlowManager","offline.gamemastering",1,0,[("start",[],1),("update",[],1)],[])]
def game(seed,plain=False,flags=0,skip=None,twice=None,wrappers=40,code=CONST-0x900,relro=PAGE-0x700,full=False,head=HEAD,moved=0,loaded=0,again=False,calls="f_context"):
    r=random.Random(seed); fill=lambda n: bytes(r.getrandbits(8) for _ in range(n))
    text=bytearray(fill(0x1000)*(code//0x1000+1))[:code]; img=image70("offline",OTHER,lambda i: 39 if i==3 else i); want={}
    size=len(img); tail=-size%PAGE+0x1000-(0x1200 if full else 0); end=DATA+size+tail; spots=r.sample(range(1,code//0x400-1),20); where=iter(sorted(spots)) if again else iter(spots)
    place=lambda: next(where)*0x400+16*r.randrange(8)
    data=lambda: RELRO+8*r.randrange(0x40,(end-RELRO)//8-0x400)
    def put(at,tokens,to=0,call=None):
        b=bytearray(fill(len(tokens)))
        for i,x in enumerate(tokens): b[i]=b[i] if x in("??","@@","##") else int(x,16)
        i=tokens.index("@@") if "@@" in tokens else -1
        if i>=0: b[i:i+4]=P("<i",to-(at+i+4))
        if "##" in tokens: i=tokens.index("##"); b[i:i+4]=P("<I",wrappers)
        if call is not None: b+=P("<i",call-(at+len(b)+4))
        text[at:at+len(b)]=b
    for k,(f,d,s) in enumerate(SIGN):
        at,to=place(),data()
        if f: want[f]=at
        if d: want[d]=to
        if k!=skip: put(at,s,to)
        if k==twice: put(place(),s,to)
    want["g_wrappers"]=data(); put(place()+5,WRAP,want["g_wrappers"],want[calls]); want["n_wrappers"]=wrappers       # not at the start of a function
    ups=[place() for _ in range(3)]
    for at,h in zip(ups,(head,HEAD,HEAD)): text[at:at+8]=h
    want.update(zip(("update","gui_update","flow_update"),ups)); want.update(update_id=2,gui_update_id=4,flow_update_id=6)
    up=lambda v,to: -(-v//to)*to
    want.update(tdb=DATA+0x100,data_end=DATA+size,code_end=code,constants=CONST,constants_end=RELRO,exe_end=up(end,PAGE),types=1508,methods=7)
    want["ptrs"]=up(end,0x100); want["ptrs_end"]=want["exe_end"]
    if want["ptrs_end"]-want["ptrs"]<1600: want["ptrs"]=up(RELRO+relro,0x100); want["ptrs_end"]=DATA
    parts=[(1,CODE,bytes(text),code),(1,CONST,fill(0x80)*0x1FF,0xFF80),(0x61000010,RELRO,bytes(relro),relro),(1,DATA,bytes(img),size+tail)]
    n=len(parts); eh=bytearray(64); eh[:4]=b"\x7fELF"; eh[0x20:0x28]=P("<Q",64); eh[0x36:0x3A]=P("<HH",56,n+1)
    at=0x1000; prog=P("<IIQQQQQQ",0x6474e551,6,0,0,0,0,0,0); blocks=b""; body=b""          # the first program header is one that is not loaded
    for i,(t,va,b,mem) in enumerate(parts):
        prog+=P("<IIQQQQQQ",t,4,at+len(body) if plain else 0x7000000,va,0,len(b),mem,PAGE); blocks+=P("<4Q",0x800|flags|(i+1)<<20,at+len(body),len(b),len(b)); body+=b+bytes(-len(b)%16)
    sh=bytearray(0x20); sh[:4]=b"\x54\x14\xf5\xee"; sh[0x18:0x1A]=P("<H",n)
    exe=(bytes(eh)+prog if plain else bytes(sh)+blocks+bytes(eh)+prog).ljust(at,b"\0")+body
    live=bytearray(img[0x100:]); m=struct.unpack_from("<Q",live,0x70)[0]
    for i,a in zip((2,4,6),ups): live[m+16*i+8:m+16*i+16]=P("<Q",BASE+a)
    if moved: live[0xC:0x10]=P("<I",1508+moved)
    live[0xE8:0xF0]=P("<Q",loaded)
    want["exe_size"]=len(exe)
    return text,exe,P("<8sQQQII16s8x",b"RE2VIVA1",BASE,BASE+DATA+0x100,len(live),0,5,b"PPSA03953")+live,want
ok=True
with tempfile.TemporaryDirectory() as d:
    def run(name,why=None,seed=1,patch=None,**k):
        global ok
        code,exe,live,want=game(seed,**k)
        if patch: code[want[patch]+3]^=255                             # changed only in the open game
        for f,b in (("e",exe),("l",live),("c",code)): open(d+"/"+f,"wb").write(b)
        r=subprocess.run([EXE,d+"/e",d+"/l",d+"/c"],capture_output=True,text=True)
        got={a:int(b,0) for a,b in re.findall(r"\.(\w+) = (\w+)",r.stdout)}
        bad=[] if not why else ["it was not refused"]*(not r.returncode)+[r.stdout]*(why not in r.stdout)
        if not why: bad=[(a,hex(want[a]),got.get(a)) for a in want if got.get(a)!=want[a]]+[r.stdout+r.stderr]*bool(r.returncode)
        ok&=not bad; print("OK " if not bad else "FAIL","build:",name,*bad[:5])
    for s in range(1,6): run("signed file, layout %d"%s,seed=s); run("plain ELF, layout %d"%s,seed=s,plain=True)
    run("the pointers go after the read-only data when the last page is full",full=True)
    for k in range(len(SIGN)): run("without piece %d"%(k+1),"piece %d of the engine appears 0 times"%(k+1),skip=k)
    run("a piece that is twice","piece 3 of the engine appears 2 times",twice=2)
    run("another number of wrappers","needs 40 wrappers and the game has 41",wrappers=41)
    run("a table that is handed over to something else","not handed over as expected",calls="f_begin")
    run("an encrypted file","encrypted or compressed",flags=2)
    run("a game that is not the installed one","the open game is not the installed one",moved=1)
    for f in ("update","f_context","f_end"): run("the open game has other code in "+f,"the code of the open game is not the one in the installed file",patch=f)
    run("the same with the mod already in it",patch="update",loaded=0x880000001)
    run("no room after the code","no room after the code",code=CONST-0xC0)
    run("no room for the pointers","no room for the pointers",full=True,relro=PAGE-0x100)
    run("another start in the function that runs once per frame","does not begin as expected",head=b"\x55\x48\x89\xE5\x53\x50\x90\x90")
raise SystemExit(not ok)
