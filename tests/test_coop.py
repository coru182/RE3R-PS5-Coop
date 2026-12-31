# The mod inside the simulated game. Needs, in the environment:
#   EBOOT, LIVE        your eboot.bin and the snapshot made by re3dump.elf (tdb_live.bin)
#   FIXED              python3 tests/sim_setup.py listing.txt
#   WEAPONS, PLAYABLE  the same with "weapons" or "playable" after listing.txt
#   WRAPPERS           wrappers.bin
# Build with: make re3coop_pc WAIT=22. With arguments it only runs the cases whose name has one of them.
import json, subprocess, sys, tempfile, os, re, shutil
from concurrent.futures import ThreadPoolExecutor
exe=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","re3coop_pc")
F=os.environ["FIXED"]; empty=re.sub(r"(\d+:o\d+,)(\d+):v1,(\d+:o71930)",r"\1\2:v0,\3",F); assert empty!=F
rays=re.sub(r"v0$","v1",F); assert rays!=F
BUILD=re.search(r'BUILD +"(\d+)"',open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","payload","loader.c")).read())[1]
START,READY="[notice] re3coop 0.1.0-alpha, build %s: starting. Stay in the main menu"%BUILD,"[notice] re3coop %s: Mod ready. Load your save."%BUILD        # which one is running goes in front
SWITCH,SESSION="the playable character comes and goes","the session: join, use the menu, leave"
QUIET="There is no character available"               # this one goes with the messages turned off
CASES=(("ok",6,("Player 2 has a weapon","fires: weapon 21","asking the weapon",START,READY),os.environ["WEAPONS"]),("ok",6,("turning ray tracing off","@Turn ray tracing off"),rays),("ok",6,("Player 2 is Carlos","ray tracing: off","registered as character 13","picture 1: full","active","camera 2: position",": started false, orders","camera 2: ToneMapping, settings","screen split","P2 1.25","(order 8)","47 installed (47 through a pointer","RE3 (PPSA03952, version 01.002.003), pid 5","player 2 joins","made for player 2"),F),
 ("ok",6,(QUIET,"there is no character for player 2 here","not shown: re3coop 0.1.0-alpha, build","not shown: Mod ready. Load your save."),empty),("nomem",3,("no free memory",),F),("lowmem",5,("too little memory for the type database",),F),
 ("other",1,("this version of RE3 is not supported (PPSA03952, version 01.002.003). Nothing was modified","its type database: 87677 types and 592443 methods","0 encrypted, hash 0xec2243f023f1c33b"),F),("dirty",1,("already loaded",),F),("nofunc",1,("missing 'strtod'",),F),("noplayer",6,("no player appeared",),F),
 ("ok",6,(SWITCH,"hooks in place after 30 frames, 0 missing","areas ready: 11","Carlos (playable) is player 2","requests stopped inside: 1","objects 1, ranges 11, inside 0, playable character offline.survivor.player.PlayerCondition",
  "camera record: inside their own true, outside the game's true, far 1000","damage to what took the place of an old record: 0","perfect dodge: player 1's holds camera 2 false, player 2's 0.50 true, player 1's end lets go false, and player 2's true","a turn of the camera: player 1's in camera 2 false, player 2's 0.40 s true false 1.50 0.25","pad reads true, by hand true","the first character is the playable one: camera behind them until the screen splits true","out: playable nil, objects 0, ranges 0",
  "after pressing many times: all or nothing true","characters player 2 had: offline.survivor.player.PlayerCondition\n","old camera records written to: 0"),os.environ["PLAYABLE"]),
 ("ok",6,(SESSION,"session: 30 good, 0 bad","decimal answers from 0.40 to 0.80"),os.environ["WEAPONS"]))
HERE=os.path.dirname(os.path.abspath(__file__))
def one(c):
    # The options live in the data folder: with "auto" player 2 joins alone; in the session case they join with the buttons.
    mod={SWITCH:"sim_playable.lua",SESSION:"sim_session.lua"}.get(c[2][0])
    with tempfile.TemporaryDirectory() as d:
        shutil.copy(os.environ["WRAPPERS"],d+"/wrappers.bin")
        if mod: os.mkdir(d+"/mod"); shutil.copy(os.path.join(HERE,mod),d+"/mod/")
        # The pretend game only has what the playable character needs in its own case; in the others player 2 is a companion.
        # Half of the cases read the options from the folder used by the builds before the first release.
        o={"auto":mod!="sim_session.lua","companion":mod!="sim_playable.lua","messages":c[2][0]!=QUIET}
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
        if txt[0]==QUIET: e+=["it showed "+l for l in r.stdout.split("\n") if l.startswith("[notice]") and "no player appeared" not in l]
        g=g and not e; ok&=g
        print("OK " if g else "FAIL","coop:",m,txt[0],*e[:4],sep=" ")
        if not g: print([t for t in texts if t not in r.stdout],r.returncode,r.stdout[-3000:],r.stderr)
# The reports: what is left of the run before this one, by how its report ends.
STEP="  0:07 step 4: starting Lua inside the game\n"; JOIN=" 12:00   | [lua info] [session] player 2 joins\n"; BAD="CRASH: signal 11, address 0x0\n"; OVER="RESULT: RE3 closed. Player 2 data is saved.\n"
def report(name,mode,before,after,said,unsaid=()):
    global ok
    with tempfile.TemporaryDirectory() as d:
        shutil.copy(os.environ["WRAPPERS"],d+"/wrappers.bin"); os.mkdir(d+"/data")
        for f,t in before.items(): open(d+"/"+f,"w").write(t)
        r=subprocess.run([exe],env={**os.environ,"MODE":mode,"OUT":d,"FIXED":F},capture_output=True,text=True)
        got={f:open(d+"/"+f).read() if os.path.exists(d+"/"+f) else None for f in ("re3coop.txt","re3coop_prev.txt","re3coop_old.txt","re3coop_crash.txt","data/last_run.json")}
    e=[f for f,t in after.items() if not (t(got[f]) if callable(t) else got[f]==t)]+[t for t in said if t not in r.stdout]+[t for t in unsaid if t in r.stdout]
    ok&=not e
    print("OK " if not e else "FAIL","reports:",name,*e[:4])
    if e: print(got,r.stdout[-1500:],r.stderr)
if len(sys.argv)<2 or "reports" in sys.argv[1:]:
    new=lambda t: bool(re.match(r"  0:0\d re3coop 0\.\d+\.\d+-alpha \(build \d+\), firmware",t or "")) and "RESULT: " in t
    a=STEP+JOIN+" 12:40 "+BAD+" 12:40 RESULT: the game crashed.\n"
    report("a crash right after joining","other",{"re3coop.txt":a,"re3coop_prev.txt":"older"},{"re3coop.txt":new,"re3coop_prev.txt":a,"re3coop_old.txt":None,"re3coop_crash.txt":a,"data/last_run.json":'{"ended":"crash","soon":true}'},("ended in a crash right after player 2 joined","[notice] re3coop %s: the last run ended in a crash. Its report is re3coop_crash.txt."%BUILD))
    a=STEP+JOIN+" 45:00   | [lua info] pulse\n"
    report("one that just stops","other",{"re3coop.txt":a},{"re3coop_prev.txt":a,"re3coop_crash.txt":a,"data/last_run.json":'{"ended":"cut","soon":false}'},("was cut short: its report","the last run was cut short"))
    a=STEP.strip()[5:]+"\n  | [lua info] [session] player 2 joins\n"+BAD
    report("a crash in a report of an older build, without times","other",{"re3coop.txt":a},{"re3coop_crash.txt":a,"data/last_run.json":'{"ended":"crash","soon":false}'},("ended in a crash: its report",))
    a=STEP+JOIN+" 50:00 "+OVER
    report("one that ended well","other",{"re3coop.txt":a,"re3coop_crash.txt":"kept","data/last_run.json":'{"ended":"crash","soon":true}'},{"re3coop_prev.txt":a,"re3coop_crash.txt":"kept","data/last_run.json":None},(),("the last run",))
    report("nothing before","other",{},{"re3coop.txt":new,"re3coop_prev.txt":None,"re3coop_crash.txt":None,"data/last_run.json":None},(),("the last run",))
    report("without messages, a problem is told all the same","other",{"re3coop.txt":STEP+JOIN+BAD,"data/coop_settings.json":'{"alone": 30, "messages": false}'},{},("[notice] re3coop %s: the last run"%BUILD,"[notice] re3coop %s: this version of RE3 is not supported"%BUILD,"not shown: re3coop 0.1.0-alpha"),("[notice] re3coop 0.1.0-alpha",))
    a=STEP+JOIN
    report("sent twice: the run that is still going keeps its report","dirty",{"re3coop.txt":a,"re3coop_prev.txt":"older"},{"re3coop.txt":a,"re3coop_prev.txt":"older","re3coop_old.txt":None,"re3coop_crash.txt":None,"data/last_run.json":None},("already loaded",),("the last run",))
# Versions of RE3 that are not in the list of known ones.
NEW=os.path.join(HERE,"..","build","re3coop_new_pc")                    # the same program with an empty list
def version(name,steps,before={},change=None):
    global ok
    bad=[]; out=[]
    with tempfile.TemporaryDirectory() as d:
        shutil.copy(os.environ["WRAPPERS"],d+"/wrappers.bin"); os.mkdir(d+"/data"); json.dump({"auto":True,"companion":True},open(d+"/data/coop_settings.json","w"))
        for f,t in before.items(): open(d+"/"+f,"w").write(t)
        env={**os.environ,"OUT":d,"FIXED":F}
        if change:
            b=bytearray(open(env["EBOOT"],"rb").read()); change(b); env["EBOOT"]=d+"/eboot.bin"; open(env["EBOOT"],"wb").write(b)
        for prog,mode,rc,said in steps:
            r=subprocess.run([prog],env={**env,"MODE":mode},capture_output=True,text=True); out.append(r.stdout[-2500:]+r.stderr)
            bad+=[t for t in said if t not in r.stdout]+["it ended with %d"%r.returncode]*(r.returncode!=rc)
    ok&=not bad
    print("OK " if not bad else "FAIL","version:",name,*bad[:4])
    if bad: print(*out,sep="\n----\n")
def signed_again(b): b[0x1C]^=1
def encrypted(b): b[0x20]|=2
VERSIONS=(("a new one: it asks first, and goes ahead when it is sent again",[(NEW,"nomem",1,("is new to the mod and nobody has tried it yet. To try it, send this again. Nothing was modified","{.types = 87677, .methods = 592443, .tdb = 0x752d430,")),
    (NEW,"ok",6,("pid 5","new to the mod","[notice] re3coop %s: trying a version of RE3 that is new to the mod"%BUILD,"47 installed (47 through a pointer","screen split","player 2 joins","camera 2: ToneMapping, settings"))]),
  ("a new one with the mod already in it",[(NEW,"dirty",1,("nobody has tried it yet",)),(NEW,"dirty",1,("already loaded",))]),
  ("a new one after another new one",[(NEW,"nomem",1,("nobody has tried it yet",))],{"new_build.txt":"the numbers of the other one\n"}),
  ("a known one in another package",[(exe,"nomem",3,("it is the same program as build 1 of the list, in another package","no free memory"))],{},signed_again),
  ("an encrypted copy, known or not",[(p,"nomem",1,("the installed RE3 is an encrypted copy, which is not supported",)) for p in (exe,NEW)],{},encrypted))
if len(sys.argv)<2 or "versions" in sys.argv[1:]:
    with ThreadPoolExecutor(4) as p: list(p.map(lambda v: version(*v),VERSIONS))
raise SystemExit(not ok)
