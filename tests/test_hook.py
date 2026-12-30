# re3hook against a fake game. EBOOT: your eboot.bin (only its header is read).
import subprocess, tempfile, os
from concurrent.futures import ThreadPoolExecutor
exe=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","re3hook_pc")
CASES=(("ok",0,"WORKS (method 1). InputSystem"),("second",0,"WORKS (method 1). GUIMaster"),("none",6,"no function"),("dataonly",3,"but code is not"),("perm",0,"method 2). Input"),("kernel",0,"method 3). Input"),("codekernel",0,"method 3). Input"),("silent",2,"no method"),("other",1,"Nothing was modified"),("original",1,"is the original"),("nofile",1,"could not read the installed eboot.bin"),("otherfile",1,"is not the supported"),("busy",2,"is not free"))
def one(c):
    with tempfile.TemporaryDirectory() as d: return subprocess.run([exe],env={"MODE":c[0],"OUT":d,"EBOOT":os.environ["EBOOT"]},capture_output=True,text=True)
ok=True
with ThreadPoolExecutor(13) as p:
    for (m,rc,txt),r in zip(CASES,p.map(one,CASES)):
        g=r.returncode==rc and txt in r.stdout; ok&=g; print("OK " if g else "FAIL","hook:",m)
        if not g: print(r.returncode,r.stdout,r.stderr)
raise SystemExit(not ok)
