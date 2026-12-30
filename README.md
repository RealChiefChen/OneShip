# OneShip

A 3D co-op game for up to five players in a universe without an end. Everyone is on the
same ship, and each person runs one station: Pilot, Gunner, Engineer, Comms or Power.
Go wherever you like: dock at space stations, take jump gates, or let the hyperdrive
throw you 10,000 km away. There is no finish line. See how far you get before the ship
is lost. On the way you may get into an ion storm, meet a warship that is three kilometers
long, or see something very large glide past in the fog. Do not shoot at that.

Made for **Godot 4.8**. Also tested on 4.4.1, 4.5.1, 4.6 and 4.7.

## Play

1. In Godot, choose **Import**, pick `project.godot`, then press **F5**.
2. One player clicks **Host a game**. The lobby shows an address.
3. The others type that address and click **Join**.
4. Everyone takes a station and the captain (the host) clicks **Launch**.

**World seed:** the captain can type a number or a word in the lobby. The same seed
always makes the same world, with every asteroid, station and gate in the same place.
Without one, every mission gets a new random world. The menu (Esc) shows which one you
are in.

Everyone needs the same version of the project. To share it with people who do
not have Godot, use **Project > Export** and send them the exported game.

**Same network:** this works as is. Allow Godot through the firewall if asked.
**Over the internet:** forward UDP port 7777 on the host's router, or put everyone
on a VPN such as Tailscale and use the host's VPN address.

With fewer than five players, move between empty stations with F1 to F5. Smaller
crews face fewer and weaker enemies. If you press the key of a station that is
taken, its holder is asked to swap. Players can also join in the middle of a mission.

## Settings

They are on the home screen and in the menu (Esc). Every setting has a **Reset** button
that puts it back to its default, and a tip that shows up when the mouse rests on its name.

- **General:** volume and mouse.
- **Display:** window mode, monitor, V-Sync, frame rate limits, brightness, a frame rate
  counter, the renderer and, on Linux, the display server.
- **Graphics:** one **Quality** level for all of it, or each part by itself: 3D resolution,
  smooth edges, shadows, fog, glow, model detail, effects, space dust, and how often the
  instruments are drawn again.

**If the game is slow:** choose a lower Quality first. After that, a lower 3D resolution
helps the most. The panels stay sharp either way.

**On Linux:** *Exclusive full screen* is the quickest, because the desktop's compositor
stays out of the way. On a Wayland desktop, try Wayland as the display server. If the
settings say that the processor has to draw everything, the driver of the graphics card is
missing. For AMD and Intel it is part of Mesa.

**Renderer:** Compatibility uses OpenGL. It runs on older laptops too and is the quickest
on most computers. Mobile and Forward+ use Vulkan or something like it. They look nearly
the same and have a few more options. A new renderer or display server is used from the
next start on. If the game does not come back, start it again: it then uses the last one
that worked. If the screen stays black, delete `renderer.cfg` and `settings.cfg`. They are in
`~/.local/share/godot/app_userdata/OneShip` on Linux and in
`%APPDATA%\Godot\app_userdata\OneShip` on Windows.

**The first mission on a computer** takes a few seconds longer to open. The graphics driver
gets everything ready then, so that nothing stutters later. It does so again after a new
driver or other graphics settings.

## Stations

| | Job | Controls |
|---|---|---|
| **Pilot** (F1) | Steer, dodge, dock at stations, fly into jump gates, fire the mini gun | Mouse or arrows steer, X or middle click centers the stick, W/S throttle, A/D roll, left click or F mini gun, Shift boost, Space brake, C outside view |
| **Gunner** (F2) | Aim the turrets and torpedoes, manage the shields | Mouse aims, left click fires, right click or F torpedo, Q switches between the top and bottom turret, Shift zoom, W/A/S/D strengthen one shield, X balance, R raise or lower, Tab frees the cursor for the buttons |
| **Engineer** (F3) | Weld the hull, cool and restart the engines, charge the hyperdrive | W/S or 1-6 choose, Space weld, hold Q/E to vent an engine, R restart, J hyperdrive, drag the hologram to turn it |
| **Comms** (F4) | Find stations and gates, scan contacts, mark targets | W/S choose, A/D, wheel or drag the knob to tune, 1 send to helm, 2 send to gunner |
| **Power** (F5) | Share out the reactor's power, reset breakers | A/D choose a role, W/S give or take power, Q/E reactor output, arrows type a code |

Everywhere: **G takes one bar of power from the Power station's own share**, V accepts a
swap, H hides the key list, Esc opens the menu. Every button on the control panels has a
key as well.

The plate along the top of a station shows who is where and how much power they get.
Click a station there, or press its key, to move to it. The Pilot has the same on a panel
in the cockpit, overhead, and moves with the keys.

**Steering:** the stick stays where you leave it, and the ship keeps turning until
you move the mouse back or center the stick.

**Flying:** there is no friction in space. The engines push the ship the way its nose
points, and it keeps going at the same speed, in the same direction, until they push
again. Turning only points the nose somewhere else. Take the throttle back to zero to
coast, and hold Space to fire the engines against your course until the ship stands
still. There is no top speed, so start braking early. Shots keep the ship's speed.

**Space stations:** every station has an opening with a barrier of energy in it. Fly
through the barrier, at any speed, and the station takes over and brings the ship in.
Everyone sees the station from outside until somebody in the crew presses a key. Then it
lets the ship go again. Nothing can hurt the ship in there, and enemies that wait outside
give up after a while. The station repairs everything: hull, engines, shields, breakers and
the reactor. Nothing has to cool down or load any more either. Torpedoes still come from
supply pods, and the hyperdrive keeps the charge that it has.

**Titans** are warships, three kilometers long. They turn up by chance and fly slowly past the
ship. Their guns shoot at every enemy that comes close, so they are a good place to go when
you are in trouble. You can dock at a titan as well. Its hangar is at the stern, below the
engines, and works like that of a space station. Just mind that it moves.

**Jump gates:** fly into the ring and you come out of another gate, hundreds or thousands
of kilometers away. That one always leads back.

**Hyperdrive:** the Engineer switches it on with J. It only charges while the Engineer
has 100% power or more, and it takes 60 seconds of that. With less power it waits, but it
keeps what it has. Once it is charged, J takes the ship 10,000 km away, the way its nose
points.

**Enemies** come in waves and get tougher with each of the first three jumps.

**Asteroid clusters:** some asteroids fly in swarms. They circle around each other, but none
of them ever gets farther than a third of a kilometer from the middle. So you can fly around
a cluster, or wait for a gap.

**Ion storms** come up by chance and blow over after a few minutes. They are 20,000 km wide.
Inside, you cannot see farther than 300 m, and every scan takes twice as long. Comms can see
how far away the edge of the closest storm is.

**The kraken** is more than a kilometer long. It minds its own business until somebody shoots
at it. Then it tries to eat the ship: it gets hold of it with its arms and pulls it into its
mouth. There are a few ways out of that. Hurt it until it lets go. Let the Pilot boost away,
with extra power and an Engineer who vents the engines. Jump. Or get close to a station, a
titan or a gate, because it does not go there.

**Peaceful:** the captain can choose this difficulty in the lobby. Enemies still show
up, but they never fire lasers or torpedoes.

**Pausing:** if you are the only player and the game runs on your own computer,
Esc freezes everything. With a second player, or on a server somewhere else, the
ship keeps flying while the menu is open.

### How the stations depend on each other

- **Fog:** everything is clear up to 1 km from the ship, very blurry beyond that and
  invisible from 2 km. In an ion storm those are 150 m and 300 m. Only the sensors reach
  farther, if Comms has enough power.
- **Only the Pilot can really see out.** The Gunner has one small window that shows
  nothing but outlines. The Engineer has a hologram and Comms a sensor scope, but no
  window at all, so call out what you see. Bearings on the Comms panel are the same
  numbers as on the scales in the Gunner's window.
- **The guns cannot shoot through the ship.** In the Gunner's window the ship is a
  solid white shape, and the turret stops where it begins. Press Q to see whether the
  other turret has a clear shot.
- **Comms** is the only one who can find stations, gates and titans. They send out beacons that
  can be picked up from 8 km away, and the closest ones always can. A beacon does not tell
  what it is or where, that takes a scan. The crew recognizes what it has scanned when it
  comes back. Stations and gates also work without a scan if you just run into them.
- In the Gunner's window, whatever Comms has scanned is filled in, red if it is hostile
  and green if not, with its name above it. Comms can send any number of contacts to the
  Pilot and the Gunner at once, and sending one again takes it back. The Pilot's
  instruments follow the one closest to straight ahead. Only scanned enemies show up on
  the Gunner's tracker and get a marker for where to shoot, and they take 30% more
  damage.
- **Torpedoes** go where the turret points and chase whatever was closest to the
  crosshair, scanned or not. A blue diamond marks it if it has been scanned. If nothing
  is close, they go for the closest target Comms has marked, or for the first enemy they find
  by themselves. They can also stop enemy torpedoes.
- **Power** never has enough for everyone. A role at 100% needs six bars, and the
  reactor makes 21 for five roles. Two more bars run a role at 125% and 150%, but they
  strain its breaker until it trips. Pushing the reactor makes more, but also heat.
- **A station with no power at all is switched off** until it gets some back. Without
  helm power the ship just drifts, and keeps spinning if it was turning. The Power
  station always works, but its own share runs the reactor's cooling, so watch the heat
  when others help themselves.
- **The welding torch** gets 10% faster with every weld in a row and repairs that much
  more. A miss puts it back to normal. When something is as good as new, the torch
  moves on to the next broken part.
- **If any one hull section reaches zero, the ship is lost.** Only the Engineer can see
  how the hull is doing, so call it out. The Pilot can turn the weak side away from the
  enemy, the Gunner can shield it, the Engineer can weld it.
- Throttle, boost and brakes heat the engines. Coasting lets them cool. The Engineer has
  to keep up with the Pilot.

## Change things

Most numbers are constants at the top of the script they belong to.

| To change | Look in |
|---|---|
| Acceleration, handling, crash damage | `ship/systems/helm.gd` |
| The Pilot's mini gun | `ship/systems/minigun.gd` |
| How power, heat and breakers work | `ship/systems/power_grid.gd` |
| Turrets, torpedo lock, shields | `ship/systems/weapons.gd`, `shields.gd` |
| Torpedo speed, damage and blast | `projectiles/torpedo.gd` and `torpedo.tscn` |
| Hull, welding, engines | `ship/systems/damage_control.gd`, `engines.gd` |
| How far the hyperdrive jumps and how long it charges | `ship/systems/hyperdrive.gd` |
| Scanning | `ship/systems/sensors.gd` |
| Enemy waves, difficulty, jump gate charge time | `game/mission.gd` |
| How often titans and the kraken turn up, and how close they pass | `game/encounters.gd` |
| How many asteroids, stations, gates and pods there are, and fog colors | `world/universe.gd` |
| What is in a cluster of asteroids, and how fast they fly | `world/asteroid_cluster.gd` |
| How often ion storms come up, how long they last and what they do | `world/ion_storms.gd` |
| What stations are called and painted like | `world/space_station.gd` |
| How docking works and how long it takes, for stations and titans | `world/dock.gd` |
| What titans are called and painted like, and their guns | `world/titan.gd`, `titan_guns.gd` |
| How strong, fast and hungry the kraken is, and how it moves its arms | `enemies/kraken.gd`, `kraken_arms.gd` |
| The shape of the stations, the titans and the kraken | `build_station.py`, `build_titan.py` and `build_kraken.py` in `tools/`, which need Python with numpy |
| The sounds of storms, titans and the kraken | `tools/build_sounds.py`, which needs Python with numpy |
| The view of the station while docked | `ui/docking_view.gd` |
| What can be set, the defaults and the quality levels | `autoload/settings.gd` |
| The settings on the screen | `ui/settings_panel.gd` |
| The version number on the home screen | **Project > Project Settings > Application > Config > Version** |
| Where the fog starts and ends | `assets/shaders/fog.gdshaderinc` |
| One enemy's health, speed and guns | its scene in `enemies/`, in the Inspector |
| Keys | **Project > Project Settings > Input Map** |
| A station's screen | its folder in `stations/` |
| The look of the control panels | `ui/console/console.gd` |
| The plate along the top of the stations, and the Pilot's overhead panel | `ui/crew_panel.gd`, `stations/pilot/crew_page.gd` |
| The outlines in the Gunner's window | `stations/gunner/outline_view.gd`, `assets/shaders/outline_view.gdshader` |
| The white ship in that window, and how close to it the guns can aim | `stations/gunner/ship_shape_material.tres`, `ship/systems/firing_arc.gd` |
| The head-up display and the cockpit's two screens | `flight_display.gd`, `radar_page.gd`, `systems_page.gd` in `stations/pilot/` |
| The cockpit's shape, buttons, and which lights blink | `tools/build_cockpit.py`, which needs Python with numpy |
| The reactor's lightning | `stations/power/lightning.gd` |

**Add an enemy:** duplicate a scene in `enemies/`, change its values in the
Inspector, list it in `ENTITY_SCENES` in `game/game.gd`, then use its name in
`WAVES` in `game/mission.gd`.

**Add a setting:** add a variable with its default to `autoload/settings.gd`, its name to
`KEYS` there, and a row to `ui/settings_panel.gd`. Its Reset button comes with the row.

**Replace a model or sound:** overwrite the file in `assets/` and keep its name.
The models are painted in plain colors, eight at most, without pictures. See "What keeps
it fast" for the reason.
The ship's model needs parts called `HullFore`, `HullAft`, `HullPort`,
`HullStarboard`, `EnginePort` and `EngineStarboard`, which show the damage. Where the
turrets can aim is worked out from the ship's model, so that adapts by itself.

## How the endless world works

Everything that has a place of its own gets it from the world seed, so nothing about the
world is stored or sent. `world/universe.gd` turns the seed and a place into the same
random numbers every time, builds what is near the ship and forgets what is far behind.
Asteroids in a cluster move, but where they are only depends on the seed and on the clock of
the mission.

Titans, the kraken and ion storms do not come from the seed. The host decides by chance when
and where they turn up, see `game/encounters.gd` and `world/ion_storms.gd`.

Positions in a 3D scene get coarser the farther something is from the middle. A few
kilometers out things start to flicker, and at 200 km the cockpit falls apart. So the ship
never gets there: as soon as it is 250 m from the middle, everything is moved back. Where
the middle is right now is a `Place`: a cubic kilometer, counted in whole numbers, and
where inside it. The numbers go up to two billion kilometers in every direction.

If you add something that moves around in the scene, it has to move back with the rest.
Anything with a `Contact` does already. For the rest, see `_stay_in_the_middle()` in
`game/game.gd`. Do not keep positions in variables for longer than a moment.

## What keeps it fast

- **Every surface of a model is drawn on its own**, up to four times in each frame. When
  Godot imports a model, `tools/one_surface.gd` joins everything that is painted
  differently into a single surface. For a new model, choose that file under **Import >
  Import Script**. The cockpit's surfaces are joined by `tools/build_cockpit.py`.
- **A new shader stops the game for a moment** when it is drawn for the first time. If an
  effect has a shader of its own, add it to the list in `game/warm_up.gd`. Then it gets
  ready before the mission starts.
- **Blurry fog is hard work for a graphics card.** It only looks for distant things where
  `world/space_fog.gd` says that there are some. Asteroids and everything with a `Contact`
  are found by themselves. If you put anything else that is solid into space and it can be
  more than a kilometer away, add it there. Otherwise the fog hides it. How far one can see is
  a parameter that all shaders share, `visibility` in the project settings.
- **A shadow map has only so many pixels.** The closer they are together, the sharper the
  shadows, and that costs nothing. So every view of the ship tells the sun how far sharp
  shadows have to reach, see `sharp_until` in `world/sun.gd`.
- **A control panel has hundreds of shapes.** `ui/console/ink.gd` collects them, so that
  each instrument is drawn in one go. What never changes goes on a layer of its own, see
  `ui/console/layer.gd`.
- **Nobody can read a number 144 times a second.** What a station shows on its
  instruments belongs in `read_instruments()`, which runs as often as the settings say.
  Only what has to move smoothly belongs in `update()`.
- **What can be worked out does not have to be sent.** The world comes from its seed, and
  shots fly by themselves once everyone knows where they started. The same goes for a titan,
  because it always flies straight on, and for the arms of the kraken.
- **There can be hundreds of asteroids.** Not every version of Godot has room for a shader value
  that is different for each of them. So how an asteroid turns follows from its size.

## How the multiplayer works

The host runs the whole simulation and the other players send requests to it. A
button press goes from a station screen to a method on a ship system, then to the
host, which checks that the sender really holds that station before acting. The
result comes back to everyone. Each system lists what it shares in `synced()`, so
sharing something new means adding a variable and putting its name in that list.

Every player has their own middle of the scene, so a position that is sent needs the
origin that it was measured from. See `offset_from()` in `world/universe.gd`.

Whatever changes all the time goes into one small message: the shared values that have
changed, new shots and hits, and where everything is. In a fight there are 30 of them a
second, and 10 while nothing much happens. See `_send_update()` in `game/game.gd`. Such a
message can get lost on the way, so a value that has changed is sent three times, and shots
and hits are sent twice. Players send their controls the same way. `game/message.gd` packs
all of it into as few bytes as possible. What is written there has to be read again in the
same order.

If you change any function marked `@rpc`, a `synced()` list, what is written into a
message, where the turrets can aim, or how the world is made from the seed, raise
`PROTOCOL` in `autoload/net.gd`. Older copies are then refused with a clear message.

## Test alone

**Debug > Customize Run Instances** in Godot starts several copies at once. Give
each its own launch arguments to skip the menus:

```
-- --host --name=Ana --role=pilot --launch
-- --join=127.0.0.1 --name=Ben --role=gunner
```

To run a server that nobody plays on, where the first to join is captain:

```
godot --headless --path . -- --server
```

Add `--port=9000` to use another port and `--seed=42` to choose the world.

Nobody wants to wait for the kraken to test it. With `--meet=titan,kraken,storm`, or only some
of them, they are there soon after the mission begins:

```
-- --host --role=pilot --launch --meet=kraken
```

## Good to know

- If the host leaves, the mission ends for everyone.
- There is no voice chat. Use Discord or similar alongside it.

The font is Chakra Petch, under the SIL Open Font License (`assets/fonts/OFL.txt`).
The models, sounds and shaders were made for this project.
