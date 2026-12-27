import subprocess, tempfile, os
from concurrent.futures import ThreadPoolExecutor
exe=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","re3hook_pc")
CASOS=(("ok",0,"FUNCIONA (metodo 1). InputSystem"),("segunda",0,"FUNCIONA (metodo 1). GUIMaster"),("nada",6,"ninguna funcion"),("solodatos",3,"pero no en el codigo"),("permiso",0,"metodo 2). Input"),("kernel",0,"metodo 3). Input"),("codkernel",0,"metodo 3). Input"),("mudo",2,"ningun metodo"),("otra",1,"No se toco nada"),("original",1,"es el original"),("sinarchivo",1,"no pude leer el eboot.bin"),("otroarchivo",1,"no es el analizado"),("ocupado",2,"no esta libre"))
def uno(c):
    with tempfile.TemporaryDirectory() as d: return subprocess.run([exe],env={"MODO":c[0],"SALIDA":d,"EBOOT":os.environ["EBOOT"]},capture_output=True,text=True)
ok=True
with ThreadPoolExecutor(12) as p:
    for (m,rc,txt),r in zip(CASOS,p.map(uno,CASOS)):
        g=r.returncode==rc and txt in r.stdout; ok&=g; print("OK " if g else "MAL","hook:",m)
        if not g: print(r.returncode,r.stdout,r.stderr)
raise SystemExit(not ok)
