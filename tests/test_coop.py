# The mod inside the simulated game. Needs, in the environment:
#   EBOOT, LIVE        your eboot.bin and the snapshot made by re3dump.elf (tdb_live.bin)
#   FIXED              python3 tests/sim_setup.py listing.txt
#   WEAPONS, PLAYABLE  the same with "weapons" or "playable" after listing.txt
#   WRAPPERS           wrappers.bin
# Build with: make re3coop_pc WAIT=18. With arguments it only runs the cases whose name has one of them.
import json, subprocess, sys, tempfile, os, re, shutil
from concurrent.futures import ThreadPoolExecutor
exe=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","re3coop_pc")
F=os.environ["FIXED"]; empty=re.sub(r"(\d+:o\d+,)(\d+):v1,(\d+:o71930)",r"\1\2:v0,\3",F); assert empty!=F
rays=re.sub(r"v0$","v1",F); assert rays!=F
SWITCH,SESSION="the playable character comes and goes","the session: join, use the menu, leave"
CASES=(("ok",6,("Player 2 has a weapon","fires: weapon 21","asking the weapon"),os.environ["WEAPONS"]),("ok",6,("turning ray tracing off","@Turn ray tracing off"),rays),("ok",6,("Player 2 is Carlos","ray tracing: off","registered as character 13","picture 1: full","active","camera 2: position",": started false, orders","camera 2: ToneMapping, settings","screen split","P2 1.25","(order 8)","44 installed (44 through a pointer","player 2 joins","made for player 2"),F),
 ("ok",6,("There is no character available","there is no character for player 2 here"),empty),("nomem",3,("no free memory",),F),("lowmem",5,("too little memory for the type database",),F),
 ("other",1,("this version of RE3 is not supported. Nothing was modified",),F),("dirty",1,("already loaded",),F),("nofunc",1,("missing 'strtod'",),F),("noplayer",6,("no player appeared",),F),
 ("ok",6,(SWITCH,"hooks in place after 30 frames, 0 missing","areas ready: 11","Carlos (playable) is player 2","requests stopped inside: 1","objects 1, ranges 11, inside 0, playable character offline.survivor.player.PlayerCondition",
  "camera record: inside their own true, outside the game's true, far 1000","damage to what took the place of an old record: 0","perfect dodge: player 1's holds camera 2 false, player 2's 0.50 true, player 1's end lets go false, and player 2's true","a turn of the camera: player 1's in camera 2 false, player 2's 0.40 s true false 1.50 0.25","pad reads true, by hand true","the first character is the playable one: camera behind them until the screen splits true","out: playable nil, objects 0, ranges 0",
  "after pressing many times: all or nothing true","characters player 2 had: offline.survivor.player.PlayerCondition\n","old camera records written to: 0"),os.environ["PLAYABLE"]),
 ("ok",6,(SESSION,"session: 23 good, 0 bad"),os.environ["WEAPONS"]))
HERE=os.path.dirname(os.path.abspath(__file__))
def one(c):
    # The options live in the data folder: with "auto" player 2 joins alone; in the session case they join with the buttons.
    mod={SWITCH:"sim_playable.lua",SESSION:"sim_session.lua"}.get(c[2][0])
    with tempfile.TemporaryDirectory() as d:
        shutil.copy(os.environ["WRAPPERS"],d+"/wrappers.bin")
        if mod: os.mkdir(d+"/mod"); shutil.copy(os.path.join(HERE,mod),d+"/mod/")
        # The pretend game only has what the playable character needs in its own case; in the others player 2 is a companion.
        # Half of the cases read the options from the folder used by the builds before the first release.
        o={"auto":mod!="sim_session.lua","companion":mod!="sim_playable.lua"}
        f=d+("/data" if mod or CASES.index(c)%2 else "/datos"); os.mkdir(f); json.dump(o,open(f+"/coop_settings.json","w"))
        r=subprocess.run([exe],env={**os.environ,"MODE":c[0],"OUT":d,"FIXED":c[3]},capture_output=True,text=True)
        r.saved=json.load(open(d+"/data/coop_settings.json")) if mod=="sim_session.lua" and os.path.exists(d+"/data/coop_settings.json") else None
        return r
WHOLE=("turning ray tracing off","There is no character")            # in these the screen is not split
ok=True
with ThreadPoolExecutor(12) as p:
    CHOSEN=[c for c in CASES if len(sys.argv)<2 or any(a in c[2][0] for a in sys.argv[1:])]
    for (m,rc,txt,_),r in zip(CHOSEN,p.map(one,CHOSEN)):
        texts=txt[1:] if txt[0] in (SWITCH,SESSION) else txt
        g=r.returncode==rc and all(t in r.stdout for t in texts) and "OVER-RELEASED" not in r.stdout
        e=[l for l in r.stdout.split("\n") if "ERROR" in l and "data camera 2" not in l and "FATAL" not in l]
        if txt[0].startswith(WHOLE) and "screen split" in r.stdout: e.append("it split the screen")
        if txt[0]==SESSION and not (r.saved and r.saved["endless"]==1 and r.saved["damage"]==1): e.append("the options were not saved: %s"%r.saved)
        g=g and not e; ok&=g
        print("OK " if g else "FAIL","coop:",m,txt[0],*e[:4],sep=" ")
        if not g: print([t for t in texts if t not in r.stdout],r.returncode,r.stdout[-3000:],r.stderr)
raise SystemExit(not ok)
