# Uso: EBOOT, VIVA, FIJOS (tests/fijos3.py listado), ARMAS (tests/fijos3.py listado armas), JUGABLE (lo mismo con jugable) y ENVOLTORIOS (envoltorios.bin). Compilar con: make re3coop_pc ESPERA=18
import json, subprocess, tempfile, os, re, shutil
from concurrent.futures import ThreadPoolExecutor
exe=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","re3coop_pc")
F=os.environ["FIJOS"]; vacio=re.sub(r"(\d+:o\d+,)(\d+):v1,(\d+:o71930)",r"\1\2:v0,\3",F); assert vacio!=F
rayos=re.sub(r"v0$","v1",F); assert rayos!=F
CASOS=(("ok",6,("El jugador 2 tiene un arma","dispara: arma 21","se lo pido al arma"),os.environ["ARMAS"]),("ok",6,("apago el trazado de rayos","@Turn ray tracing off"),rayos),("ok",6,("Aparecio Carlos","trazado de rayos: apagado","registrado como personaje 13","imagen 1: completa","activo","camara 2: lugar",": arranco false, ordenes","camara 2: ToneMapping, ajustes","pantalla dividida","J2 1.25","(orden 8)","35 installed (35 by pointer","player 2 joins","made for player 2"),F),
 ("ok",6,("no hay un personaje disponible","there is no character for player 2 here"),vacio),("sinmem",3,("no free memory",),F),("pocamem",5,("no alcanza para los tipos",),F),
 ("otra",1,("this version of RE3 is not supported. Nothing was modified",),F),("sucio",1,("already loaded",),F),("sinfuncion",1,("missing 'strtod'",),F),("sinjugador",6,("no player appeared",),F),
 ("ok",6,("el personaje jugable entra y sale","enganches puestos a los 30 cuadros, faltan 0","zonas armadas: 11","Carlos jugable: es el jugador 2","pedidos frenados adentro: 1","objetos 1, zonas 11, adentro 0, personaje jugable offline.survivor.player.PlayerCondition",
  "ficha de la camara: adentro la suya true, afuera la del juego true, lejos 1000","roto de lo que ocupa el lugar de una ficha vieja: 0","lecturas del control true, a mano true","volvio el de antes: offline.survivor.npc.NpcCondition, objetos 0, zonas 0","fichas viejas de la camara con algo escrito: 0"),os.environ["JUGABLE"]),
 ("ok",6,("la sesion: entra, usa el menu y sale","session: 15 good, 0 bad"),os.environ["ARMAS"]))
AQUI=os.path.dirname(os.path.abspath(__file__))
def uno(c):
    # Las opciones quedan en la carpeta de datos: con "auto" el jugador 2 entra solo; en la de la sesion entra con los botones.
    mod={"el personaje jugable entra y sale":"jugable_sim.lua","la sesion: entra, usa el menu y sale":"session_sim.lua"}.get(c[2][0])
    with tempfile.TemporaryDirectory() as d:
        shutil.copy(os.environ["ENVOLTORIOS"],d+"/envoltorios.bin")
        if mod: os.mkdir(d+"/mod"); shutil.copy(os.path.join(AQUI,mod),d+"/mod/")
        if mod!="session_sim.lua":
            os.mkdir(d+"/datos"); open(d+"/datos/coop_settings.json","w").write('{"auto":true}')
        r=subprocess.run([exe],env={**os.environ,"MODO":c[0],"SALIDA":d,"FIJOS":c[3]},capture_output=True,text=True)
        r.guardado=json.load(open(d+"/datos/coop_settings.json")) if mod=="session_sim.lua" and os.path.exists(d+"/datos/coop_settings.json") else None
        return r
ENTERA=("apago el trazado","no hay un personaje")            # en estas la pantalla no se divide
ok=True
with ThreadPoolExecutor(12) as p:
    for (m,rc,txt,_),r in zip(CASOS,p.map(uno,CASOS)):
        lista=txt[1:] if txt[0].startswith(("el personaje","la sesion")) else txt
        g=r.returncode==rc and all(t in r.stdout for t in lista) and "SOLTADO DE MAS" not in r.stdout
        e=[l for l in r.stdout.split("\n") if "ERROR" in l and "invencible" not in l and "datos camara 2" not in l and "FATAL" not in l]
        if txt[0].startswith(ENTERA) and "pantalla dividida" in r.stdout: e.append("dividio la pantalla")
        if txt[0].startswith("la sesion") and not (r.guardado and r.guardado["endless"]==1 and r.guardado["damage"]==1): e.append("las opciones no quedaron guardadas: %s"%r.guardado)
        g=g and not e; ok&=g
        print("OK " if g else "MAL","coop:",m,txt[0],*e[:4],sep=" ")
        if not g: print(r.returncode,r.stdout[-3000:],r.stderr)
raise SystemExit(not ok)
