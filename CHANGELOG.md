# Changelog

Numbers are the builds of `re3coop.elf`, written in the first line of the log.

## 48: 0.1.0-alpha

Not yet confirmed on console.

- What is around player 2 stays loaded when player 1 goes on. The game only keeps the maps that player 1's place needs, so when player 1 went through a gate, the end of the street that player 2 was looking at was gone. Now it keeps the maps of both places, while they are less than 60 m apart and in the same part of the story. If something is switched off all the same, player 2 goes with player 1, as in build 47.
- Player 2 stays still while the item box is open, with the camera where it is, as player 1 does. The left stick moves the cursor, like the D-pad. Held, it goes on by itself and stops at the edges.
- Player 2 can store all of their weapons but one. The ones that player 1 cannot use, or has already, used to stay out: now they wait in the box for player 2 alone, and are kept with the rest of their things.
- The button of an item box whose place was not loaded could appear where there was nothing.
- Going back to the main menu of the game showed some errors at the top of the screen.

## 47: 0.1.0-alpha

On console player 2 opens the item box, takes things out and stores them, gates and doors are pushed as player 1 pushes them, and icons keep their shape. Some of Carlos's weapons could not be stored, he could walk around with the box open, and part of a street was unloaded around him: see build 48.

- Player 2 opens the item box. The game has two kinds of box, and build 46 only looked for one of them. Whatever lies next to it that player 2 cannot take no longer gets in the way of the button.
- Player 2 pushes doors as player 1 does: from the same distance, with a hand if they walk and with the shoulder if they run, with the same wait, and with the weight of the door. They bump into the ones that are locked. Until now it opened by itself when they were almost two metres away. This goes for every door that swings, with one leaf or two.
- When player 1 goes on and the game switches off anything around player 2, they go with player 1. Before, only the map of the floor they were standing on counted, and a wall, a gate or a sign in front of them could be of another one and disappear.
- The icons over things, and their labels, have the right shape from the first frame. They were drawn too wide for a moment when they appeared, and on coming back from the inventory or the map.
- The messages at the top of the screen say which build is running. *Debug messages*, on the page *Report* of the co-op menu, turns them off. Problems are always shown.
- A passage of player 2 could take for its own what another mechanism did at the same moment.

## 46: 0.1.0-alpha

On console, enemies that die far from player 1 now fall smoothly. Player 2 could not open the item box, see build 47. The rest is not confirmed.

- Player 2 opens the item box, with **Cross** next to it. It is the same one for both: what one leaves, the other finds, and it is kept in player 1's save as always. The list is the game's own, next to player 2's inventory and on their half, with the name of each thing, how many there are and a line that says why something cannot be taken out or stored. It does not stop the game. What the story needs has to be taken out by player 1.
- Enemies that die far from player 1 fall as smoothly as they walked. The game animates an enemy less often the farther it is from player 1; the mod already prevented that for the living ones, but let go of them as soon as they died.
- The bodies that player 2 has in front stay. The game clears a body away when player 1's camera has its back to it, and it could go in plain sight of player 2.
- The camera of player 2 did not make some of the turns it makes by itself, because it was missing something from another file. Which turns the characters have was not written in the report for the same reason.
- When player 2 left and joined again, the first step with their weapon could fail and was only tried again a moment later, if the weapon had not finished loading.

## 45: 0.1.0-alpha

On console the new pages of the menu, *Mark this moment*, changing the options, pausing and going on from the second controller, and leaving and joining again work, at 60 fps all along. Not confirmed: tougher enemies, getting up alone, aim assist for player 2, and other versions of the game. Builds 44 and 45 change nothing in how weapons, enemies or the inventory work, unless it is asked for in the menu.

- The co-op menu has two more pages. *Help* has player 2's buttons. *Report* marks the moment in which something looks wrong, and says where the report is, where to send it, how the last run ended and which version this is.
- *Mark this moment* writes in the report where both characters are and what they are doing, their weapons, both cameras and the enemies nearby, and again once a second for five seconds.
- The report has the time on every line, the options in use, and the part of the story and the place each time they change.
- The report of a run that ended in a crash, or that was cut short because the console hung, is kept apart as `re3coop_crash.txt`, and a notice says so the next time. It used to be lost when the payload was sent twice.
- It is no longer tied to one executable. With any other version of RE3 for PS5, from another region or with another update, it looks in the installed file for everything it needs. If it is all there, it says that the version is new to it and tries it when the payload is sent again. If something is missing, the report says what, and which version it is.
- *Weapons on joining*: with *Only their own*, Carlos arrives with his rifle, his pistol, his knife and grenades, and player 1 hands over the rest.
- *Start over with their things* puts player 2's ammo, healing items, shortcuts and weapons back as they were the first time.
- *Enemies with two players*: as always, tougher (one and a half times) or twice as tough. It only counts while player 2 is playing, and only for how much it takes to bring them down; they stagger and lose limbs as before.
- *Getting up alone*: when player 2 is down and nobody comes, they get up with little health after 30 seconds, after 60, or never. It was always 40, and nothing said so. Their half counts it now.
- **Options** on the second controller stops the game and goes on with it, as on the first one.
- *Aim assist* for player 2: as player 1 has it in the game's options, off, half way or full. It is the game's own, the one that slows the stick down over an enemy.
- With *Join automatically* on, if the last run ended right after player 2 joined, the next one waits for the buttons.
- If player 2 pushes the stick one way and another for five seconds and their character stays where it is, their half says how to get out of it, and the report keeps what the character was doing. It was seen after some scenes.

## 44: 0.1.0-alpha

Tested with build 45. On console R3 and the quick turn move player 2's camera as they move player 1's. The turns after a grab and after a perfect dodge are not confirmed. The log also shows that Carlos has no motion of his own for stepping back: with R1 and the stick still he goes forwards.

- The turns that the camera of the game makes by itself are there for player 2 too: R3 puts it behind them, the quick turn takes it around in the time it takes player 1's, and it turns when something grabs them and in the other moments each character has written. R3 did nothing for player 2.
- After a perfect dodge, or Carlos's counter, going on aiming takes player 2's camera to that enemy and their body with it, as with player 1. The game was asking player 1's camera for it.
- Some moves show the character in their own way, with the camera closer or to one side. Player 2's do it on their half and no longer reach player 1's.
- The log tells what R1 does with each weapon for each player and which motions each character has for getting out of the way, who has the weapons that were handed over, and which turns the camera of each character makes.

## 43: 0.1.0-alpha

On console the camera of player 2 matches player 1's, 0.00 m apart and with the same zoom, and aiming with a pistol, the shotgun and the rifle feels the same for both. The slowing down over an enemy could not be judged: it was off in the game's options. Build 42 was tested with this one.

- Carlos is seen with the camera of the game. Each character brings the settings of theirs: from how far, how high and with how much zoom they are seen standing, jogging, hurt or aiming each kind of weapon, and how softly it goes from one to the other. The game only uses player 1's, so his had one distance to walk and one to aim, made up for the mod.
- The right stick turns that camera as it turns player 1's, with the speeds chosen in the game's own options and the same limits up and down. *Camera speed* and *Aiming speed* of the mod's menu are a percentage of that: with 100 both players turn alike.
- The stick slows down while an enemy is under the reticle, as much as the level chosen in the game's options, as it does for player 1.
- The reticle on player 2's half is the game's own, a different one for each kind of weapon, and it closes as their aim settles. It was a fixed cross drawn by the mod.
- Player 2 arrives where there is room and floor: at either side of player 1, behind, in front or closer, and in the same place if there is nowhere else. In a narrow place they could arrive inside a wall or without floor below.
- What player 1 may have connected besides their controller, such as the controllers of a headset, is not taken for player 2's while there is a real one.
- The log of the run before is kept, as `re3coop_prev.txt`. Sending the payload a second time used to erase it.

## 42: 0.1.0-alpha

On console the knife, the grenades and handing them over work, and Carlos holds the RAI-DEN well.

- Carlos has his knife, hand grenades and flash grenades, as in his own chapters. He starts with two grenades of each kind. They are equipped from the inventory or the D-pad and used like player 1's: L2 to aim, and R2 to throw or to strike. R2 alone does nothing with a knife, for either of them. There is no reticle with them, as for player 1.
- Grenades run out. The counter is the game's own one for them, a picture and how many are left, and after the last one the hand stays empty until another weapon is chosen, as with player 1.
- Player 2 picks up the grenades that are lying around, and *Give to Carlos* and *Give to Jill* hand them over, any amount. Each of them has their own knife, and it stays with them.
- The weapons of the shop that are not guns, the rocket launchers and the Hot Dogger, can be given to Carlos, and he can give them back. He does not start with them.
- In player 2's inventory a weapon shows the parts it has on, takes one place or two depending on them, and shows the sign of infinity if it never runs out, all as in player 1's.
- With infinite ammo grenades are not used up. What there was comes back when it is turned off.
- The first time, the D-pad gets a weapon of each kind instead of the first four of the list.
- Both characters point their weapons in turns, each with their own camera. If the console stopped one of them halfway, the other went on after two milliseconds and could look at the wrong camera for a frame; it waits longer now.

## 41: 0.1.0-alpha

On console R2 cuts the reload of the shotgun short every time, and rifles and pistols fire and reload at the same pace with both players.

- Carlos gets out of reloading the shotgun as fast as Jill, when it is full and when R2 cuts it short. His motion for that loads the whole weapon a second time before he can fire again: it took him 287 frames to fill it up and her 172. He now goes straight to the end of it, and the weapon's own motion goes with him.
- The shotgun waits 74 frames between two shots and the magnum 58, as measured on console with Jill. They were 62 and 50.
- The bullets of the magnum go in at the same moment of the reload as with Jill.
- A press of R2 that ends before the next shot is possible no longer counts for Carlos, as it does not for Jill. Held, it does.
- The RAI-DEN keeps Carlos's own motions and pace. It was treated like Jill's magnum, but it is sold in the shop for both of them and its motions are complete.

## 40: 0.1.0-alpha

On console Carlos holds the magnum well from the first time and his weapon points at what the reticle marks. Cutting the reload of the shotgun short did not let him fire any sooner: the game did end it, but his way out of it takes three seconds. The log compared both players with the shotgun and the magnum.

- Carlos's weapon points at what the reticle marks, with every weapon and also looking up and down. His back and arms were following player 1's camera. How far the reticle's target is now counts enemies too, not only walls, as for player 1.
- Pulling R2 while Carlos reloads the shotgun ends the reload and fires with the shells that are already in, as with Jill.
- Carlos holds the magnums well from the first time he takes one out. Until he had aimed with a pistol once, his left hand went to a wrong place.
- The bullets of a magnum go in during the motion of the reload, at the same moment as with his pistol. They went in when it ended.
- Carlos fires each weapon at the same pace as Jill. The magnum fired as fast as his pistol, and the shotgun with the semi-automatic barrel was slower in his hands than in hers. The pace is measured when she fires the same weapon. A press of R2 just before the next shot is possible counts, as with Jill.
- The log compares both players weapon by weapon: time between shots, reloads, and how far the barrel is from the reticle.

## 39: 0.1.0-alpha

On console the magnums reload and the shotgun fires one shell at a time. The magnum was held badly the first time and well afterwards. The reload of the shotgun could not be cut short to fire, and Carlos's weapon did not point at what the reticle marked.

- Reloading a magnum puts the bullets in. Carlos made the motion and the magazine stayed empty.
- Carlos holds the magnums with both hands. When aiming, his left hand hung in the air below the weapon. He now uses them with the motions of his pistol, and his left hand goes to the same place as with the pistol.
- Carlos's shotgun fires one shell at a time, at the same pace as Jill's, also with R2 held. All the shells came out at once, and the motion of the shot, started again every few frames, turned his body sideways. That motion is also softer now.
- All of this also applies to player 1 in the parts where they are Carlos, with the weapons player 2 gives them.

## 38: 0.1.0-alpha

On console player 2 could reload every weapon but the magnums, where the motion ran and no bullet went in, and combining ammo with them from the inventory did load them. The shotgun fired all its shells at once. Carlos's left hand was still off the magnum when aiming: carrying it with his arms down, below, was not what looked wrong.

- Player 2 can reload again. Neither Square nor firing with an empty magazine did anything with the playable character: the game only works out for player 1's inventory whether the weapon in the hand can be reloaded.
- The button to break free from a grab is only on the side of whoever was grabbed. Player 1 saw player 2's as well, from any distance, and could free them by pressing it.
- Carlos carries the magnums with his arms down, like Jill, and no longer next to his face with the other hand open. Aiming, firing and reloading with them do not change.
- If player 2 has not a single round left for any weapon, trying to fire or reload gives them one handgun magazine. Until now only the companion had this.
- Turning infinite ammo off, or giving away the last rounds of a kind, no longer leaves player 2 with rounds that the counter does not show.

## 37: 0.1.0-alpha

On console, giving things to the other player worked and the shutter looked much better. Player 2 could not reload any weapon, the button to break free from their grabs was on player 1's screen too, and the magnum still looked wrong in Carlos's hands.

- Player 2 is always one of the game's playable characters: Carlos, or Jill in the parts where player 1 is Carlos. The "Character" option is gone from the menu. A companion of the story is no longer taken over and goes on by itself.
- *Give to Carlos* in player 1's inventory and *Give to Jill* in player 2's: ammo, healing items, what can be mixed and weapons, any amount, at any distance. What the story needs stays with player 1.
- Enemies notice player 2 even if player 1 is far away. The ones leaning, eating or sitting get up when player 2 gets close, the ones that guard a zone no longer forget them, the ones after player 2 do not stop when player 1 enters a safe room, and the ones in the background move smoothly near player 2 too. They notice player 2 from a little further than before.
- Under a half-open shutter, player 2 faces the same way as player 1. The animation turned them to one side.
- Pressing the join buttons many times in a row counts once. It could bring player 2 back as another character, even as a second Jill.

## 36: 0.1.0-alpha, first build

The first version meant for everyone. On console, joining, leaving, the options menu and the playable character worked for a whole session of 18 minutes. With the playable character the animation of the shutter looked worse than with the companion, enemies ignored player 2 far from player 1, and pressing the join buttons many times brought player 2 back as Jill.

- Player 2 no longer appears by itself. They join by holding the touchpad and pressing Options on the second controller, and leave the same way. Without player 2 the game runs as usual: full screen, ray tracing as it was, no companion.
- Leaving waits for a grab, a door or a change of character to end, saves player 2's items, makes the enemies let go and removes the character through the same steps the game uses. A companion that belongs to the story is given back to the game instead, with its own behavior, full health and unable to die.
- Player 2's character no longer stays in the saved games. The game writes its companion into every save, so earlier test builds left Carlos in them. On a console that ran those builds, he is taken out right after loading.
- Options menu, from either controller, by holding L3 and R3 for a second: join, leave, bring player 2, character, infinite ammo, damage taken, join automatically, camera speed, vertical axis, vibration and trigger effect. The options are kept between sessions. While player 1 has it open, the game gets none of their buttons.
- The playable character is now chosen in that menu. Holding L3 and R3 for two seconds no longer switches to it.
- A short press of L3 and R3 brings player 2 next to player 1. L1 and D-pad down no longer does.
- Every message is in English or Spanish, following the language of the game, and so are the ones of the payload, in English. The ones meant only for testing are gone.
- If there is no character for player 2 in some part of the game, a message says so and the screen stays whole until there is one.
- The plenty of ammo given to both players for testing is gone. It is now the "Infinite ammo" option, off at first. Player 2's real count comes back when it is turned off.
- The payload tells apart a closed game, another game and a build that is not supported.
- The options menu and player 2's inventory make the sounds of the game's own menus, each in the same case as in player 1's: moving, choosing, equipping, combining, healing, assigning a shortcut and picking things up.
- Leaving with the inventory open no longer keeps it open, which also stopped the options menu from opening with the second controller.
- If the second controller turns off and comes back, it is recognised again.
- The log is in English. It lists which buttons the second controller gives, in case the combination to join does nothing.
- Options and player 2's items are kept in `/data/re3core/data`. What earlier test builds saved in `/data/re3core/datos` is still read.

## 35

Not yet confirmed on console.

- The playable character no longer crashes the game when it takes player 2's place. The game creates its camera record again on every frame and frees the old one, and the mod was writing player 2's camera into it. Player 2 now has a record of its own, and only the pointer is exchanged.
- Half-open shutters are crossed only with the X icon, from either side, whether or not player 1 has been through. Pushing against them does nothing. The mod asks for the game's animation, and if the game refuses it player 2 walks to the other side instead of jumping there.
- Magnums are carried like player 2's pistol while not aiming. 34 already meant to do this, but the game picks a character's movement set only when something changes, such as the weapon in hand, and the change came too late.
- Player 2's walk follows health as soon as it changes. It used to wait for the next weapon change.
- The report says how the game crosses each kind of passage with player 1, how player 1 carries each weapon, and the recoil of every weapon instead of only the first one used.
- Both players still get plenty of ammo, for testing.

## 34

On console the playable character loaded, got dressed and took player 2's place, and then the game crashed. Half-open shutters could be crossed again, but player 2 jumped to the other side on getting close, without an animation and only with player 1 already inside. The magnum was still held wrong. Recoil and vibration are not yet confirmed.

- Experimental: player 2 can be one of the game's playable characters instead of a companion, with all of its own movements: dodge, quick turn, strafing, reloads and recoil. **L3 + R3** held for two seconds on the second controller switches between both. The companion is still the one that appears first.
- Half-open shutters can be crossed again. The X icon appears next to them, and pressing it or pushing against them starts the game's animation. If the game refuses it, player 2 is taken to the other side. Shutters player 1 has used are remembered.
- Recoil has the right size. The game gives the camera jump in radians and as a displacement, and 33 read it as degrees per frame, about 50 times too small. The camera also shakes with each shot.
- The shotgun's shot animation is back to how it was in 32.
- The dodge and strafing orders added in 33 are gone from the companion. It does not have the code that runs them, so they only made it jerk.
- Player 2's controller no longer vibrates with player 1's shots and reloads. Both controllers were listening to the same vibration channel.
- Magnum 31 is carried like player 2's own pistol while not aiming.
- Both players get plenty of ammo, for testing. Player 2's real count is kept apart and is the one saved.

## 33

Worse than 32 on console: half-open shutters could not be crossed at all, the dodge made player 2 jerk, strafing did nothing, recoil was barely visible and it broke the shotgun's animation, and player 2's controller kept vibrating with player 1's shots.

- Player 2 strafes like player 1. The body and the gaze now follow the camera and only the movement follows the stick. Before, all three followed the stick, so the character turned around to walk sideways.
- R1 dodges, and back plus Circle makes a quick turn, with the game's own orders. A dodge cannot be hit or grabbed for its first 26 frames. If the order moves nothing, the dodge animation is looked up by name and played directly.
- Half-open shutters use the game's animation. They turned out to be `EsGimmickTerrainJump`, which 32 did not cover.
- Places the game's animation cannot cross for player 2 show the X icon and are crossed on pressing it, like a door, instead of by pushing against them.
- Recoil: player 2's camera jumps with every shot, using the weapon's own recoil curve. The shot animation is damped less on the shotgun and not at all on magnums.
- Magnum 31 is carried with both hands. It fell back to a flashlight pose, with nothing in the other hand.
- The game's vibration and trigger effects stay on player 1's controller. They followed the last active controller.

## 32

Confirmed on console: movement is much better, and enemies grab both players. Half-open shutters were crossed without an animation, strafing turned the body, weapons had no visible recoil, and player 2's controller vibrated with player 1's shots. Bosses are not yet confirmed.

- Player 2 turns like player 1. The body used to be rotated towards the stick on top of the movement animation, which made it jerk on turns. Now only the animation turns it, as the game does for player 1, with player 1's turning settings and a round dead zone.
- Player 2 walks and jogs according to health, with the game's own hurt movements.
- Enemies within 62 meters of player 2 animate at full rate. The game animates enemies less often the farther they are from player 1.
- Player 2 goes under half-open shutters and through narrow gaps with the game's animation, by pushing against them. In other spots with a fixed animation (ladders, jumps), player 2 is carried across once player 1 has been through.
- While an enemy holds player 2, nothing else drives the body, so the game's grab animation plays alone.
- Bosses let go too: one grenade, grenade launcher or rocket hit, two from a shotgun or magnum, ten from an automatic. A pistol never frees from a boss.

## 31

Confirmed on console: enemies chase player 2 with player 1 far away, the weapon change animation, the command menu without the selector, and freeing the other player by shooting. Turning was jerky, distant enemies animated at a low rate, and some passages with a fixed animation blocked player 2.

- Enemies react to player 2 with player 1 far away. The game also stops enemies from moving depending on the area player 1 is in, and lets them think less the farther away player 1 is. Neither applies now to enemies chasing player 2.
- Enemies that are not chasing anyone notice player 2 from behind too: when close, when player 2 jogs nearby, or when player 2 fires.
- Player 2 changes weapon with the game's own weapon change order and its animation. If the order does nothing, the weapon is placed in the hand directly, as before.
- Shooting an enemy that is grabbing the other player makes it let go: one shot with a shotgun, magnum or grenade launcher, three with a pistol, five with an automatic. Bosses do not let go.
- The command menu no longer shows a leftover quantity selector next to the commands.

## 30

Confirmed on console: the command menu, the D-pad cross, moving items, assigning shortcuts, combining ammo with weapons, doors, and player 2's light bar, triggers and vibration. The command menu showed a quantity selector that did not belong there, changing weapon had no animation, and enemies ignored player 2 with player 1 far away. Combining plants is not yet confirmed.

- The command menu is visible again. In 29 it opened, but outside player 2's half: slot positions are relative to their list.
- The D-pad cross animates like player 1's: it fades in, highlights the pressed slot without covering its icon, and fades out one second after the last press. Empty directions light up too.
- Items keep their slot. **Square** moves an item and swaps it with what is there. Healing player 1 is now in the command menu only.
- Assigning a shortcut shows the game's label for what will happen. Choosing the direction an item already has clears it.
- The help line and the button hints use the game's own piece, with its button icons.
- No more on-screen notification every time player 2 changes weapon.

## 29

On console the command menu was not visible, and the pressed slot of the cross was covered by a solid color. The game's texts load and the cross fits. The rest is not yet confirmed.

- Enemies chasing player 2 can attack when player 1 is in another area of the map. The game only lets enemies in player 1's area attack. They also notice player 2 from farther away.
- Doors open about half a second after player 2 pushes them, stay open while player 2 is in the doorway, and can be pushed again right away if they close.
- The command menu is the game's own, with its icons. Its texts, the inventory title and the button hints come from the game, in the console's language.
- The shortcut cross fits in player 2's half with long weapons on every side.
- The health bars at the bottom of both halves are gone. The inventory still shows player 2's health.
- Player 2's controller: the light bar shows health with the game's colors, the adaptive triggers use the data of each weapon, and shots and hits vibrate. The game's options to turn off triggers and vibration are respected.

## 28

Inventory confirmed on console. A long weapon on the right side of the shortcut cross went off the screen, doors were slow to open, and enemies ignored player 2 with player 1 in another area. Combining is not yet confirmed.

- Player 2's inventory is built from the game's own interface: slots, equipped mark, shortcut cross, health readout and description. If a piece cannot be used, the mod draws it in the same place. L3 switches between the two while the inventory is open.
- Cross opens a command menu for the selected item: equip, use, heal player 1, combine and shortcut. Herbs and gunpowder combine by the game's own recipes, and ammo combines with its weapon to load it.
- Player 2 can pick up gunpowder and the herbs that do not heal by themselves.
- The D-pad uses the assigned shortcuts, which are kept between sessions. Its previous actions now need L1.
- Player 2's ammo counter only shows while aiming, shooting or reloading, and shortly after.
- Items show the game's item card when player 2 is near and when they are picked up, instead of a text message.
- Button icons on world objects no longer look squeezed for up to a second when they appear.

## 27

Inventory and kept items confirmed on console. Healing player 1 is not yet confirmed.

- Player 2's inventory now looks like the game's own: a grid with the game's item pictures, counts, name, description and health readout.
- With a healing item selected, Square heals player 1 when they are close.
- Player 2's ammo and healing items are kept between sessions, in `/data/re3core/data/player2.json`. Delete that file to start over.
- Player 2's interface goes away in the same frame the pause menu opens.

## 26

Movement and the inventory's behavior confirmed on console; its look was too plain.

- Player 2 turns with player 1's settings instead of a companion's, and walks and runs no faster than player 1.
- Player 2 has an inventory, opened with Triangle: weapons with their ammo, ammo by type and healing items. Cross equips a weapon or uses an item.
- The pistol now uses its spare ammo. With no rounds left in any weapon, player 2 is given one pistol magazine.
- Picking up ammo shows the new total.

## 25

Doors and the return to player 1 confirmed on console.

- Doors player 2 opens now open fully and stay open while they are near, wherever player 1 is. The game was closing them as soon as player 1 was not touching them.
- Player 2 returns to player 1 when the game unloads the area they were left in, when there is no floor under them, or beyond 60 m. This waits during story scenes, menus and grabs.
- D-pad down places player 2 on a side of player 1 that has room.

## 24

Steady lights, reload animations and shotgun pace confirmed on console. Doors opened only with player 1 next to them. The fix for player 2 not walking is not yet confirmed.

- Lights no longer flicker when the players are far apart. The game hides lights its camera cannot see, with one switch per light for both cameras; that is now off while the screen is split.
- Player 2 opens doors. A mistake made every attempt fail in 22 and 23.
- Reloading right after a shot plays its animation, including the magnums. The order was given up before the shot had finished.
- Player 2's shotgun waits about a second between shots.
- Player 2 is freed when a story scene leaves them unable to walk. D-pad down does it too.

## 23

Item pickup confirmed on console. Doors failed, and reloads right after a shot had no animation.

- Player 2 has limited ammo and reloads with Square, or by firing an empty weapon. The pistol always has spare ammo.
- Player 2 picks up ammo and healing items with Cross, and heals with D-pad left. Items cannot be taken through walls. Weapons and key items are left for player 1.
- The D-pad no longer changes the picture test mode.

## 22

- Player 2 opens doors by walking into them. Locked doors stay closed and show a message. Not yet confirmed on console.
- Player 2's camera no longer stays zoomed in after an enemy grabs player 1. Not yet confirmed on console.
- Player 2's struggle prompt sits at the same height as player 1's. Not yet confirmed on console.

## 21

- The game's interface keeps its proportions in half a screen instead of being squeezed. Confirmed on console.

## 19 and 20

- Player 2 breaks free from a grab by tapping Cross, with a prompt that looks like the game's own. Confirmed on console.

## 17 and 18

- Player 2 loses health, falls, and can be helped up by player 1. Both players have a name and a life bar. Confirmed on console.
- Player 2's camera no longer zooms in when player 1 aims, and player 1 can aim while player 2 stands nearby.

## 14 to 16

- Enemies chase and grab player 2. Confirmed on console.
- Pistols and the shotgun are held correctly, and the shotgun fires once per press. Confirmed on console.

## 11 to 13

- Player 2's shots have their own sound. Confirmed on console.
- Player 2's feet use the same ground settings as player 1's.

## 7 to 10

- Player 2 carries a visible weapon, aims with their own camera and fires. Automatic fire runs at the game's own rate. Confirmed on console.

## 1 to 6

- Player 2 appears and answers only to the second controller.
- Split screen with the game's full lighting on both halves, and a second camera that stays out of walls. Confirmed on console.
- Menus return to the full screen and split again on closing. Confirmed on console.
