# Development notes

## Building

You need clang 18, lld, `llvm-objdump-18`, Python 3 and [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk), commit `dfcd88c` or newer for firmware 14.23:

```sh
make re3coop.elf PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk
```

Extra scripts in `/data/re3core/mod/*.lua` on the console are loaded before the co-op, in alphabetical order. They can use `sdk`, `re`, `json`, `log`, `draw` and `imgui` as in REFramework.

## Payloads

| Payload | Source | Purpose |
|---|---|---|
| `re3dump.elf` | `payload/tdb_dump.c` | Read-only. Checks the build and saves its type database to `/data/re3core/tdb_live.bin` |
| `re3hook.elf` | `payload/hook_probe.c` | Hooks one harmless function for a few seconds and restores it |
| `re3coop.elf` | `payload/loader.c` | The co-op. Stays active until the game is closed |

## Tests

```sh
make test                       # the type database reader. GCC, Make and Python 3
make test-lua LUA_BIN=lua5.4    # the scripts against pretend objects. A Lua 5.4 interpreter
make test-ctx                   # the context switch (ingame/ctx.c). GCC
```

The other tests use your own copy of the game, so CI does not run them:

```sh
export EBOOT=/path/to/eboot.bin          # decrypted, supported build
make test-hook

export LIVE=/path/to/tdb_live.bin        # saved by re3dump.elf
export WRAPPERS=/path/to/wrappers.bin
make build/re3list && build/re3list $LIVE > listing.txt
export FIXED=$(python3 tests/sim_setup.py listing.txt)
export WEAPONS=$(python3 tests/sim_setup.py listing.txt weapons)
export PLAYABLE=$(python3 tests/sim_setup.py listing.txt playable)
make test-game WAIT=18
```

- `test-game` loads the same core binary that goes to the console into a simulated game. It cannot show what the real game draws or how a character reacts.
- `listing.txt` has every type, method and field of the game. `sim_setup.py` picks from it what the methods of the simulated game return.
- `wrappers.bin` holds the 6090 invocation wrapper pointers found at executable+0x6ca0010, relocated to base 0.
- `tests/test_relocate.py` compares relocated function starts with capstone's disassembly.

## Addresses

Fixed addresses live in `payload/game_version.h`, `ingame/game.c` and `ingame/hook.c`. There is almost no free space next to the game's code, so hooks jump through a pointer (`FF 25`). The pointers sit in the zeroed tail of the data segment and the relocated function starts in the runtime's own memory. Sixteen nearby slots serve functions that cannot be moved far.

The payload never reads code from an encrypted game: it first checks the installed file, and stops if it is not the supported build.

## Co-op design

### The session

`session.lua` decides when there is a player 2. `coop.lua` hands over what it needs in `__session.start` and calls `__session.step` once per frame.

- **Stages:** `out`, `in`, `free`, `gone` and back to `out`. `free` waits for whatever cannot be interrupted (a grab, a door, a character being created or changed), each with a limit of 15 seconds. `gone` waits until the game has really removed the character.
- **Whose companion it is.** The story's own companion is left alone: player 2 is always a character made by the mod. With the companion as player 2 (see below), one made by the mod (`C.made`) is removed when player 2 leaves, with `SurvivorManager.destroyPrefab` and `onRemoveNpc`. One that was already in the game (`C.story`) gets its behavior tree, directions, health and `Invincible` back and stays.
- **Saved games.** The game stores its active companion in each save and brings it back on loading (`SurvivorAssignManager.sceneIn` with reason 4). `NpcManager.IsRequestSaveIgnoreNpc` leaves it out of the next save only, so it is set again every few frames while the active companion is ours. Builds before 36 did not do it: if `player2.json` exists and the options file does not, the options remember `old_saves`, and a Carlos that follows Jill right after loading is taken out with `sceneOut`.
- **Buttons.** `InputSystem.Inhibit` is a mask of blocked buttons, one bit per `InputDefine.Kind`, and the story uses it too. While player 1 has the menu open every bit is set, and the game's own value is given back afterwards. `setInhibit(false)` is not used because it clears the whole mask.
- **Options** are in `coop_settings.json`, written by the payload process, outside the game. Out of range values are brought back into range.
- **The menu** (`menu.lua`) knows nothing about the game. It gets the buttons of both controllers, draws with `draw.*` in a screen of 1920 x 1080 and returns through callbacks. While it is open, its half is drawn on segment 60, over the interface of the game.
- **Sounds.** `C.chime(menu, what)` plays a sound of the game's own menus. Each of them has a class with its numbers (`gui.OPTION_SUB.GUI_OPTION_SUB_DECIDE`), and `GUIMaster.wwiseTriggerTarget` plays them. The ones of the inventory also depend on the item and on what is done with it, which is written first in `EsWwisePropertyIngameBehavior`.
- **Texts** are written in both languages next to each other: `C.T("english", "castellano")`. The language is the one of the game (`via.gui.GUISystem.get_MessageLanguage`).

### The character

- **Player 2 is a playable character** (`playable.lua`): a prefab with role 1 in `SurvivorManager.PrefabInfoList`, or by its path, never the one player 1 is at that moment. If the story switches player 1 to that same character, player 2 leaves and comes back as the other one. After two failures in a row a companion takes their place.
- **The companion** is an NPC prefab from the same list. After it is created it needs `set_SurvivorType` and `SurvivorManager.onChangeNpc`, as the game itself does. It was player 2 until build 36, and `"companion": true` in `coop_settings.json` brings it back to compare. It lacks the code behind dodging, strafing and recoil, which lives in `PlayerCondition`, and no order starts it. Most of the notes below about orders, aim and weapons are about it.
- **Two playable characters.** The game assumes there is one playable character, so everything that runs for the second one has to see its own controller, camera, inventory and character.
  - `ctx.c` holds copies of small memory ranges of the managers (`InputSystem`, `SurvivorManager`, `PlayerManager`, `CameraSystem`, `InventoryManager`, `EquipmentManager`, `AdaptiveTriggerManager`). When the engine calls a component or a behaviour tree of an object owned by player 2, the copies are swapped in, and swapped back when the call returns. The engine's parallel updates are turned off while this character exists.
  - Requests that would reach player 1's camera, screen or vibration are skipped inside that context. Recoil, shake and the quick turn are taken from them and applied to camera 2.
  - The character is tagged as a companion before it starts. With the player tag it registers itself as the main one and triggers player 1's cameras and zones.
  - Weapons and ammo are mirrored between the mod's inventory and the character's own.
  - Some things are worked out only for the current player's inventory. `InventoryManager.update` refreshes the mark every reload depends on (`_EnableReloadMainSlot`), so `playable.lua` calls `Inventory.UpdateenableReloadMainSlot` on player 2's every frame.
  - Pressing the buttons many times asks once: requests to join or leave are ignored for two seconds after each one, and while the character is still arriving.
  - Never exchange the contents of an object the game creates again. `MainCameraController.interpolateCamera` makes a new `CameraStatus` on every frame and frees the previous one, so writing into the old one corrupts whatever takes its place. Player 2 has its own persistent record, and only the pointer to it is exchanged. `tests/sim_playable.lua` reproduces it.
- **Orders:** the character's behaviour tree is turned off, and hooks after `SurvivorActionOrderer.updatePetientOrder` and `updatePrecedeOrder` write the order that matches the controller.
- **Camera 2** is a new object with `via.Camera` and `via.render.RenderOutput`. Player 1 uses output 1 and the left half; player 2 uses output 2 and the right half. The game treats the camera on output 1 as the main one, so player 1 has to keep it. `ToneMapping` and `LDRPostProcess` are copied from the main camera and followed as the game changes them. The other effects in the image list can be copied too. `MotionBlur` and `DepthOfField` are left out: the picture burned out while they were included. The game spreads its interface over outputs 1 and 2, so it is moved to output 1 while the screen is split.
- **Ray tracing** must be off. Two `ExperimentalRayTrace` components update the same skinned meshes from separate jobs, and the game crashes.
- **Second controller:** `InputSystem.assignInputUnit` and `InputUnit.changeDevice` are skipped for its device.

### Player 2's weapon

- Every character has a table (`WeaponEquippedPositionUserData`) that says where each weapon sits in the hand. A weapon missing from it is created and equipped, but never attached. `coop.lua` only picks from the character's own table and logs it.
- `Equipment.requestFire()` starts a shot and `Gun.executeFire()` makes it. The direction normally comes from player 1's camera, so while player 2's gun fires it is switched to fire from the muzzle towards the point player 2's camera looks at, and restored right after.
- Turning off the companion's behaviour tree also stops the action that refreshes `ActionOrderer.WatchDir`, so the character keeps aiming at a fixed heading. `coop.lua` writes that direction every frame.
- Companions take the vertical aim angle (`f_Pitch`) from player 1's camera. It is overwritten after `UpdateBehavior` with the angle of player 2's camera.
- The head and arms follow a `LookAtForceTargetOrderParam` given to `NpcManager` while player 2 aims, removed on release. The order applies to every companion in the scene.
- A weapon has two places in the hand: `Equiped` for playable characters and `Unigue0Equiped` for companions, 25 degrees apart. Player 2 uses the playable characters' animations, so it gets the first one.
- The game already lines the arms up with the crosshair to within a few degrees. Turning the body to correct the rest makes it worse: the correction builds up and twists the character. `coop.lua` only logs the error.
- The shooting animation only repeats while `b_CanRapidFire` is true. The game writes that variable for the player and never for companions, so they fire once per order. `coop.lua` sets it for rifles while R2 is held. If that is not enough it asks the gun for each shot, and then repeats the attack order. The rate of fire comes from the shooting animation, which forbids the attack order until the next shot is allowed (`SurvivorRejectPrecedeOrdersTrack`, collected in `PrecedeBits.Inhibit`). The step that applies and clears those bits (`updateActionOrder`) does not run while the companion's behaviour tree is off, so `coop.lua` does both. Asking the gun directly also fires, but without the animation and the sounds that come with it. There is a minimum of 5 frames between shots.
- The game picks a character's movement set (`TargetBankControllerBase.updateTargetBankType`) only when something changes: weapon, weapon parts, bullet or health state. The result packs the weapon in bits 0-7, its parts in 8-10, a special bullet in 11, the situation in 20-23, health in 24-27 and the costume in 28-31. To give one part of the body another set, `TreeLayer.LocalBankType` of that motion layer holds the group its motions are looked up in; -1, the usual value, follows the character's. Setting `SwitchTargetBankTypeTotalBody` makes the body start its motion again, as the game does when the weapon changes. When a motion is not in a group the engine tries group 0, empty hands; a layer that is already there is left with no motion at all.
- Enemies react to a hit by weapon, body part and accumulated stagger. The code that decides it does not look at who fired. `coop.lua` logs the first hits of both players to compare them.

- Changing weapon while aiming leaves the body in the aiming pose of the previous state (knife or empty hands), and the new gun points anywhere. `coop.lua` lowers the arms during the change, and aims again if it still sees those motions. Weapons without motions for the character are left out of the list.
- This character's shotgun shot (`SG_Hold_Shoot_base`, motion layer 4) throws the barrel up almost vertically. The body's look-at keeps the weapon on the aim point, so it answers by folding the whole torso. The recoil section of `coop.lua` lowers the blend rate of that layer to 60% while aiming, measures how far the barrel strays after each shot, and goes to 30%, then 0%, and then skips the motion if it still strays. While the attack order is held the game also restarts this shot every 3 frames, up to 5 shots per press, so `trigger()` gives the order for one shot only, waits 40 frames before the next, and the `executeFire` hook drops repeats. Rifles are not touched, and the rate is given back when the arms go down or an enemy grabs player 2.

### Carlos with Jill's weapons

The game has motions for Carlos (`pl0000`) with the shotgun and the magnums, which he never carries in his own chapters, but they were left unfinished. The section "Carlos with Jill's weapons" of `coop.lua` does what they lack, for whichever player is Carlos. Its lines in the log start with `[carlos]`.

- **Bullets of a reload.** `WeaponReloadAction` puts them in when it finds a `SurvivorReloadTrack` in the motion, through `Gun.executeReload`. `1200_MG1_Hold_Reload` has no such track. The magnums use the whole movement set of one of his pistols instead: a hook on `SurvivorMotionBankSetting.getTargetBankType` changes the weapon and parts of the result (bits 0-11) and keeps the rest. The pistol has to have its motions loaded (`SurvivorDynamicMotionController.hasMotionResource`). If a reload still ends without the call, it is made then.
- **Left hand.** `SurvivorIKLeftArmController` brings the left wrist to a joint of the weapon: `_100` for men and `_101` for women. After the legs are solved it copies the world matrix of that joint to `TargetMatrix`, and `applyMatrix` hands it to the arm. On the magnums `_100` is out of place. While Carlos aims with a pistol, its target is measured from the joint that holds the weapon (`r_weapon`), and with a magnum that same place is written to `TargetMatrix` right before `applyMatrix`. Both weapons hang from the same joint with their own offset (`LocalPosition`, `LocalRotation`), so the offsets are enough and nothing depends on which part of the body has already moved in that frame. Until a pistol has been measured, the target is `_101`, moved by what separates `_101` from `_100` on a pistol of his.
- **One shell at a time.** The attack order is there on every frame while R2 is held. What forbids the next shot is `SurvivorRejectPrecedeOrdersTrack` in the motion of the shot, and `1100_SG_Hold_Shoot_base` does not have it, so it started again every other frame. For 62 frames after each shell, `PrecedeBits.Inhibit` gets the attack order (4) right before `updatePrecedeOrder` reads it, and R2 is hidden from player 2's `InputUnit`. As a last resort the `executeFire` hook drops a shell that comes less than 20 frames after another.
- **The motion of that shot** is a full pose added on top of the aiming one (layer 4). Its blend rate goes down to 30% while he aims, as for the companion, and to 15% if the barrel still strays. Not to zero: a layer without weight could lose the marks that make the shot.

### Who enemies chase

- `EnemySensor.checkSightSensor` only looks at the current player, so enemies never see a companion. Some sections also force them to find the player on every update (`get_ForceFindingPlayer`). They can still target any survivor: `EnemyHateController` keeps a list of targets and the latest `find` request wins.
- `EnemyController.update` sets `ConditionStateBitFlag.SAME_AREA` only when the enemy is in player 1's map area, and attacks need it. The mod sets it after that update for enemies assigned to player 2.
- `EnemyAreaRestriction.updateRestrictArea` checks the enemy's map area and player 1's against per-enemy lists, and a restricted enemy walks back and forgets its target. `EnemyManager.getLOD` lowers the update level with the distance to player 1. For enemies assigned to player 2, the mod clears the player half of the restriction and returns level 0.
- Weapon change: `Equipment.set_MainType` records the new weapon, `ActionOrder.Precede.CHANGE_WEAPON` (16) asks for the animation, and `SurvivorChangeWeaponAction` calls `updateEquip`, which puts it in the hand. `NpcCondition.setEquip` skips the animation.
- The enemies of the whole game read one position, player 1's, which `EnemyManager.lateUpdate` keeps in static fields. Far from player 1 that left them asleep next to player 2. These decisions are looked at again with player 2's position (`hunt.*` in `coop.lua`):
  - **Waiting in a role** (`ConditionStateBitFlag.PLAYING_ROLE`: leaning on a car, eating, sitting, behind a window). A role starts and ends when the player walks into `ActionStartZone` and `ActionEndZone` of its `ContextParameter`, and until then the target is cleared. With player 2 in the zone the mod sets `ForceActionStartFlag` or `ForceActionEndFlag`, the game's own marks, and takes them off when they leave it. The ones that wait to see someone (`ActionEndOnFinded`) get up when they notice player 2, and the calm ones without a zone after two seconds next to them.
  - **Guarding a zone** (`EmCommonParam.TerritoryZone`). `EnemyController.lateUpdate` writes `IsInsideTerritory`; when it is false the enemy stops thinking, forgets its target and goes home. For the ones after player 2 it stays true while player 2 is inside.
  - **Safe rooms.** While player 1 is in one, no zombie may attack (`Em0000ThinkBase.isValidAttackTarget`) and all of them walk away (`EnemyLoiteringController.onChangePlayerSafeRoom`). The ones after player 2 do neither, unless player 2 is in a safe room too.
  - **Scenery.** The zombies in the background (`Em0000FeatherBody`) have no AI and are animated less often with the distance to player 1's camera (`calcDistanceLevel`). Within 26 m of player 2 they get the first level.
- `coop.lua` assigns each enemy to the closest player it can reach by sight, asks for that target with `find`, and redirects the game's own requests for player 1 while the enemy is assigned to player 2. They notice player 2 from 24 m at most, and give up at 34 m. Whoever hits an enemy gets its attention for a few seconds. `em7xxx` and `em9xxx` (bosses and Nemesis) stay with player 1. This works on console.

### Feet and sound

- Feet are placed by `via.motion.IkLeg`, which casts rays to the ground. `coop.lua` logs how the settings of a companion differ from the player's and copies the player's. Skipping rays by distance is turned off, because the distance is measured from player 1's camera. The log also shows how high and how abruptly the feet of both players move.
- Animations carry the weapon sounds and `WwiseWeaponMotionSequence` plays them on a weapon, but always on player 1's (`EquipmentManager.getMainWeaponForMotionSequence`). While player 2's step runs, a hook answers with player 2's weapon. If the companion lacks that component it is added.
- That track is not used for the gunshot. The shot is requested with a tag (group and name) sent to `WwiseTagReceiver_v2` components; `WwiseTagWeaponTrigger_v2` looks it up in its table and triggers the sound on the weapon. Player bodies have that component and companions do not. `coop.lua` adds it to player 2 with player 1's table and conditions, using player 2's weapon. It also records which tags and sounds go with player 1's shots, and repeats them for player 2 when nothing arrives by itself. Lines with `noise`, `shot` and `table of` in the log show what happened. On console the added component is enough: it receives the tag and plays the shot.
- `SoundListenerController` keeps the listening point at player 1's camera. There can be several of these components. With the screen split all of them are placed between both cameras, at most 3 metres from their own position.
- `tests/test_parts.lua` checks automatic fire, foot settings and the listening point, among other parts, against pretend objects.

### Player 1's aim and player 2's life

- The game lowers player 1's weapon when a companion is in front. `PlayerForbidAimController` casts a ray from the camera, and `ForbidCheckAimWork.get_IsHit` is true only when the object hit has an `AimCandidate` with `_IsForbidAim` set. `coop.lua` clears that flag on player 2 and leaves it on everyone else. The console report shows that player 2 had the flag set and that it was cleared. The report also says why player 1 is not aiming while the aim button is held. Aiming with player 2 directly in front is not confirmed on console.
- Player 2's camera copies player 1's field of view only while player 1 is not aiming, because aiming narrows it.
- The game never lowers a companion's hit points: `NpcCondition.onHitDamage` only plays the reaction, and `HitManager.updateDamage` returns early while the invincible flag is set. `coop.lua` clears the flag, counts the damage of each hit itself, and keeps the game's own hit points full so that no attack ends the game. At zero, player 2 cannot act until player 1 stands within 2.2 m for 2.5 seconds, or 40 seconds pass. The damage and the fallen state work on console.
- An enemy that grabs player 1 during the rescue pauses the progress. Progress only drains, slowly, when player 1 walks away. In an earlier build it drained during the grab, so a crowd around player 2 made the rescue impossible. The rescue works on console.
- Player 2 breaks free by pressing Cross eight times. `C.struggle` calls `JackDominator.rejectSelf`, the same rejection the game uses, and then sets `ForbitJack`, which makes `canJack` return false, for two seconds and while player 2 is down. This works on console. When the one held is a playable character, the enemy's grab (`EsEnemyMFsmAction_GrappleBranchBase`) also asks `EnemyManager.StartDrawUIResistActionIcon` for the game's own prompt, on the screen both share, and counts the presses of controller 1 in `UpdateGacha`. `playable.lua` skips both while the one held is player 2.
- The Cross prompt for player 2 copies the size, timing and position of the one the game shows player 1, measured on a console video. It uses `via.gui.Circle` arcs: `ArcAngle` holds start and end in degrees (clamped to 0-360), `ArcStart` is added to both, 0 is the right side, and angles grow clockwise. The round look works on console; its height next to player 1's prompt is still to be confirmed.
- **Shape of the interface.** The engine fits every `via.gui.GUI` to the size of its output, not to the part that is drawn, so in half a screen everything comes out at half its width. `shape_setup` corrects the scale tables the engine keeps in each one: `+0x90` and, for the safe area, `+0x130`, ten entries of 16 bytes each (0-2 stretch, 3-5 fit inside, 6-8 cover, 9 keeps pixels), filled for the output size at `+0x80`; anchors are at `+0x1D0`. The tables are checked against the expected values first and left alone if they differ. Full-screen filters, world-space views and interfaces with their own render target are skipped. Panels without `ResolutionAdjust`, such as icons over objects, are scaled around their own position. Everything is put back when the full screen returns.
- **Lights.** `via.render.VolumeOccludee` hides a light's object when the camera cannot see it. The result is one draw flag per light, so two cameras overwrite each other. `C.lights` disables those components while the screen is split and restores them afterwards.
- **Player 2 not walking.** `C.walk` notices a walk order with no animation and no movement for 0.6 s, writes the character's state to the report, and `C.loose` removes the story layers from `SurvivorRestrictionCollector`. If that is not enough, the character is moved by hand until the animation returns.
- **Doors.** When player 2 walks into a closed door, `C.doors` calls `EsGimmickDoorBase.requestForceOpen` with the side from `calcSide`; `requestDoorOpenKeep` is then called every frame until the door is fully open and while player 2 is within 2.2 m, because the game closes a door 0.2 s after player 1 last touched it (`_TimerContactPl`). Locked or latched doors are left alone and show a message, and nothing opens while player 1 is more than 50 m away. `requestOpenFromNPC` is not used because it starts an animation driven by the companion behavior tree, which is off for player 2.
- **Door timing.** After the request, the door waits on `_PeekedTimer` (`PeekedRoutine` 2), then opens by `PeekedWork.Speed` per frame, which decays unless player 1 pushes. `_TimerForceClose` closes it at 3 seconds. `C.doors` ends the wait, keeps the speed and holds that timer at zero while player 2 is near.
- **Areas.** The game loads maps around player 1 only. `C.stay` compares the map player 2 is in (`StayAreaController.get_LastAvailitySceneMapID`) with its load step (`EnvironmentStandbyManager.getStandbyController`, 11 = active) and moves player 2 back to player 1 when a map that was active no longer is. A downward ray that finds no floor and a 60 m limit are the fallbacks. Changes are logged as `area of player 2`.
- **Pace.** Turning is damped by `DampingParam` values: `PlayerController` holds player 1's and `NpcParam` points to user data with a companion's. `C.gait` copies the first over the second. It also measures both players' straight-line speed and lowers player 2's `MotionSpeedController.PlaySpeed` until they match, or the speed of motion layer 0 if the game ignores that value. The log shows `turn of player 2` and `pace, in m/s`.
- **Ammo.** A companion has no `Inventory`, so the game gives it endless ammo. `C.bag_setup` keeps its own count: magazine per weapon (size from `WeaponBulletUserData.getNumber`), reserve per ammo item (`ItemManager.getMainWeaponBulletIDList`) and healing items. A shot with an empty magazine is skipped in the `Gun.executeFire` hook. Reloading sends the same order the player uses (8) for a few frames; the rounds go in when the animation calls `Gun.executeReload`, one at a time for the shotgun, or after a delay if it never does. While that runs, `Equipment.enableReload` answers for player 2 whether rounds are missing, so the shotgun loop ends.
- **Items.** Items in the world are `SetItem` components. To take one, `coop.lua` calls `unregisterSetItem`, `ItemPositions.vanishItemAndSave` and `setCleared`: the game removes the object, records it in the save and updates the map. Only then is it added to player 2's count, so a failure cannot duplicate it. Weapons, key items and anything with an `AccessItemCallback` stay for player 1, who has the real inventory. A ray from player 2's chest rules out items behind walls.
- **Giving** (`give.lua`). In player 1's inventory it is one more order of the game's own menu, the one that puts things in the item box, with other words and another destination: the game draws it, with its picture and the selector for how many. In player 2's it is a row of `pieces.lua`. What player 2 gives goes in through `InventoryManager`, as if player 1 had picked it up, and player 2 loses only what really went in. What player 1 gives leaves their slot first, and player 2 gets only what really left it. Weapons are offered when the other character has a place in the hand and motions for them. A given weapon that player 1 no longer has when player 2 joins, for example after loading an earlier save, goes back to player 2. `tests/test_give.lua` covers it.
- **Inventory screen.** `draw.lua` draws item pictures with `via.gui.Texture` elements. They take the `UVSequence` sheet from the game's own item card (`EsGetItemInfoBehavior.TextureItemIcon`), or from `GUIMaster.ItemIconUVSequence`, and `GUIMaster.setWeaponIconTexture` / `setItemIconTexture` pick the picture. If no sheet is loaded, names are shown instead.
- **Passages with a fixed animation.** `EsGimmickCreep` and `EsGimmickWalkCramped` start with `startJack(side)` followed by `startCreep`/`startWalk`, and run from `updateGimmick`. Both always act on player 1. While one of them works for player 2, a hook on `PlayerJackBase.execPlayerJack` replaces the target, the stick reads as forward, and camera changes and story flags (`setFlag`) are skipped. Half-open shutters are `EsGimmickTerrainJump`: `startJack(side)`, then `_Type` and `_Rno` as `startJump` sets them, without the part meant for player 1. That animation first turns the character to the rotation of a null object of the shutter (`TargetRotNullOffset`); player 1 is turned by the camera instead, so for player 2 that object is taken off the request. Nothing starts until Cross is pressed. If the game refuses, or the animation does not start or stops midway, player 2 walks to the other side. Ladders, fences, steps and edges to jump from use the same system (`PlayerJackBase`); there the mod remembers where player 1 went through and player 2 walks along that line.
- **Recoil.** `CameraRecoilParam` holds `Yaw` and `Pitch` in radians, and `Curve` is a displacement over `CurveTime`: the camera moves by the difference between frames and stays where the curve ends. Moving the stick after `InputTime` cuts what is left.
- **Vibration.** Every DualSense listens to wave 0 of four (`VibrationWaveIndex`), so player 2's is set to 3, which the game leaves empty, and gets its own effects from `C.feel`.
- **Turning.** Player 1's `CharDir` follows the body, and the body turns through root motion driven by the difference with `MoveDir`. Setting `CharDir` for player 2 while not aiming breaks that difference, so it is only set while aiming.
- **The game's interface pieces.** `pieces.lua` creates a second `via.gui.GUI` on output 2 with the asset of each piece player 1 uses, finds its parts by name and sets the same play states the game does. The scale and anchor tables of each copy are written so the engine maps `x` to `p.x + k * x` inside player 2's half: an adjusted node ends at `anchor + scale * (position - anchor)`. Every copy writes its parts, positions and states to the report once. Positions are relative to the parent, so a node placed next to another one from a different branch needs the sum of both chains. `tests/test_pieces.lua` covers it with a fake tree, and `tests/test_bag.lua` the item grid.
- **Game texts.** `via.gui.MsgID` holds one GUID per text. They are written by its static constructor, and `via.gui.message.get(System.Guid)` returns the text in the console's language.
- **Player 2's controller.** `C.feel` sets `PSGamePadDevice.LightBarColor` with the colors in `InputSystem.LightBarColorParams`, and the triggers with `DualSenseDevice.setAdaptiveTriggerFeedback(motor, power, frequency, start, end)`. The values are in each `Arm`: `HoldAdaptiveTriggerUserData` for L2, `Fire…` and `Active…` for R2.
- **Icons on world objects.** The game creates a new interface each time one appears, so `fresh()` looks for them every frame instead of waiting for the 60-frame scan.
- **Player 2's items between sessions.** The companion has no inventory in the save, so `coop.lua` writes ammo, magazines and healing items to `player2.json` when they change. The payload process does the disk write, outside the game.
- The `hud` block draws both players' names and life bars, player 2's crosshair and the rescue messages. `coop.lua` is close to Lua's limit of 200 local variables per function, so new sections keep their locals inside a function.
