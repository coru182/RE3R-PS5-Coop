# Uso: EBOOT, VIVA, FIJOS (tests/fijos3.py listado), ARMAS (tests/fijos3.py listado armas), JUGABLE (lo mismo con jugable) y ENVOLTORIOS (envoltorios.bin). Compilar con: make re3coop_pc ESPERA=18
import subprocess, tempfile, os, re, shutil
from concurrent.futures import ThreadPoolExecutor
exe=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","re3coop_pc")
F=os.environ["FIJOS"]; vacio=re.sub(r"(\d+:o\d+,)(\d+):v1,(\d+:o71930)",r"\1\2:v0,\3",F); assert vacio!=F
rayos=re.sub(r"v0$","v1",F); assert rayos!=F
CASOS=(("ok",6,("El jugador 2 tiene un arma","dispara: arma 21","se lo pido al arma"),os.environ["ARMAS"]),("ok",6,("apago el trazado de rayos","@Apaga el trazado"),rayos),("ok",6,("Aparecio Carlos","trazado de rayos: apagado","registrado como personaje 13","imagen 1: completa","activo","camara 2: lugar",": arranco false, ordenes","camara 2: ToneMapping, ajustes","pantalla dividida","J2 1.25","(orden 8)","35 puestos (35 por puntero"),F),
 ("ok",6,("no hay un personaje disponible","pantalla dividida"),vacio),("sinmem",3,("no tiene memoria libre",),F),("pocamem",5,("no alcanza para los tipos",),F),
 ("otra",1,("No se modifico nada",),F),("sucio",1,("prueba anterior",),F),("sinfuncion",1,("falta 'strtod'",),F),("sinjugador",6,("no aparecio un jugador",),F),
 ("ok",6,("el personaje jugable entra y sale","enganches puestos a los 30 cuadros, faltan 0","zonas armadas: 11","@Carlos jugable: es el jugador 2","pedidos frenados adentro: 1","objetos 1, zonas 11, adentro 0, personaje jugable offline.survivor.player.PlayerCondition",
  "ficha de la camara: adentro la suya true, afuera la del juego true, lejos 1000","roto de lo que ocupa el lugar de una ficha vieja: 0","lecturas del control true, a mano true","volvio el de antes: offline.survivor.npc.NpcCondition, objetos 0, zonas 0","fichas viejas de la camara con algo escrito: 0"),os.environ["JUGABLE"]))
def c_rayos(t): return "@Apaga el trazado" in t
def uno(c):
    with tempfile.TemporaryDirectory() as d:
        shutil.copy(os.environ["ENVOLTORIOS"],d+"/envoltorios.bin")
        if c[3]==os.environ["JUGABLE"]:
            os.mkdir(d+"/mod"); shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)),"jugable_sim.lua"),d+"/mod/")
        return subprocess.run([exe],env={**os.environ,"MODO":c[0],"SALIDA":d,"FIJOS":c[3]},capture_output=True,text=True)
ok=True
with ThreadPoolExecutor(11) as p:
    for (m,rc,txt,_),r in zip(CASOS,p.map(uno,CASOS)):
        g=r.returncode==rc and all(t in r.stdout for t in txt[txt[0].startswith("el personaje"):]) and "SOLTADO DE MAS" not in r.stdout; ok&=g
        e=[l for l in r.stdout.split("\n") if "ERROR" in l and "invencible" not in l and "datos camara 2" not in l and "FATAL" not in l]; ok&=not e and not (c_rayos(txt) and "pantalla dividida" in r.stdout)
        print("OK " if g and not e else "MAL","coop:",m,txt[0],*e[:4],sep=" ")
        if not g: print(r.returncode,r.stdout[-3000:],r.stderr)
raise SystemExit(not ok)
