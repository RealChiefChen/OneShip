# OneShip

A 3D co-op game for up to five players. Everyone is on the same ship, and each
person runs one station: Pilot, Gunner, Engineer, Comms or Power. Find the jump
gate in each of four sectors and fly into it to get home.

Made for **Godot 4.8**. Also tested on 4.4.1, 4.5.1, 4.6 and 4.7.

## Play

1. In Godot, choose **Import**, pick `project.godot`, then press **F5**.
2. One player clicks **Host a game**. The lobby shows an address.
3. The others type that address and click **Join**.
4. Everyone takes a station and the captain (the host) clicks **Launch**.

Everyone needs the same version of the project. To share it with people who do
not have Godot, use **Project > Export** and send them the exported game.

**Same network:** this works as is. Allow Godot through the firewall if asked.
**Over the internet:** forward UDP port 7777 on the host's router, or put everyone
on a VPN such as Tailscale and use the host's VPN address.

With fewer than five players, move between empty stations with F1 to F5. Smaller
crews face fewer and weaker enemies. If you press the key of a station that is
taken, its holder is asked to swap. Players can also join in the middle of a mission.

## Stations

| | Job | Controls |
|---|---|---|
| **Pilot** (F1) | Steer, dodge, fly into the jump gates, fire the mini gun | Mouse or arrows steer, X or middle click centers the stick, W/S throttle, A/D roll, left click or F mini gun, Shift boost, Space brake, C outside view |
| **Gunner** (F2) | Aim the turrets and torpedoes, manage the shields | Mouse aims, left click fires, right click or F torpedo, Q switches between the top and bottom turret, Shift zoom, W/A/S/D strengthen one shield, X balance, R raise or lower, Tab frees the cursor for the buttons |
| **Engineer** (F3) | Weld the hull, cool and restart the engines | W/S or 1-6 choose, Space weld, hold Q/E to vent an engine, R restart, drag the hologram to turn it |
| **Comms** (F4) | Scan contacts, mark targets, keep the crew talking | W/S choose, A/D, wheel or drag the knob to tune, 1 send to helm, 2 send to gunner |
| **Power** (F5) | Share out the reactor's power, reset breakers | A/D choose a role, W/S give or take power, Q/E reactor output, arrows type a code |

Everywhere: **G takes one bar of power from the Power station's own share**, Enter
talks to the crew, V accepts a swap, H hides the key list, Esc opens the menu.
Every button on the control panels has a key as well.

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

**Peaceful:** the captain can choose this difficulty in the lobby. Enemies still show
up, but they never fire lasers or torpedoes.

**Pausing:** if you are the only player and the game runs on your own computer,
Esc freezes everything. With a second player, or on a server somewhere else, the
ship keeps flying while the menu is open.

### How the stations depend on each other

- **Fog:** everything is clear up to 1 km from the ship, very blurry beyond that and
  invisible from 2 km. Only the sensors reach farther, if Comms has enough power.
- **Only the Pilot can really see out.** The Gunner has one small window that shows
  nothing but outlines. The Engineer has a hologram and Comms a sensor scope, but no
  window at all, so call out what you see. Bearings on the Comms panel are the same
  numbers as on the scales in the Gunner's window.
- **The guns cannot shoot through the ship.** In the Gunner's window the ship is a
  solid white shape, and the turret stops where it begins. Press Q to see whether the
  other turret has a clear shot.
- **Comms** is the only one who can find the gate, but it works for a ship that flies
  into it even if it has not been scanned. In the Gunner's window, whatever
  Comms has scanned is filled in, red if it is hostile and green if not, with its name
  above it. Comms can send any number of contacts to the Pilot and the Gunner at once, and
  sending one again takes it back. The Pilot's instruments follow the one closest to
  straight ahead. Only scanned enemies show up on the Gunner's tracker and get a marker for
  where to shoot, and they take 30% more damage.
- **Torpedoes** go where the turret points and chase whatever was closest to the
  crosshair, scanned or not. A blue diamond marks it if it has been scanned. If nothing
  is close, they go for the closest target Comms has marked, or for the first enemy they find
  by themselves. They can also stop enemy torpedoes.
- **Power** never has enough for everyone. A role at 100% needs five bars, and the
  reactor makes 16 for five roles. Pushing the reactor makes more, but also heat.
- **A station with no power at all is switched off** until it gets some back. Without
  helm power the ship just drifts, and keeps spinning if it was turning. The Power
  station always works, but its own share runs the reactor's cooling, so watch the heat
  when others help themselves.
- **The welding torch** gets 10% faster with every weld in a row and repairs that much
  more. A miss puts it back to normal. When something is as good as new, the torch
  moves on to the next broken part.
- Typed messages run on Comms' power. Starve it and they arrive full of static.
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
| Scanning, messages, static | `ship/systems/sensors.gd`, `intercom.gd` |
| Number of sectors, enemy waves, difficulty, jump charge time | `game/mission.gd` |
| The version number on the home screen | **Project > Project Settings > Application > Config > Version** |
| Where the fog starts and ends | `assets/shaders/fog.gdshaderinc` |
| Asteroids and fog colors | `world/sector.gd` |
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

**Replace a model or sound:** overwrite the file in `assets/` and keep its name.
The ship's model needs parts called `HullFore`, `HullAft`, `HullPort`,
`HullStarboard`, `EnginePort` and `EngineStarboard`, which show the damage. Where the
turrets can aim is worked out from the ship's model, so that adapts by itself.

## How the multiplayer works

The host runs the whole simulation and the other players send requests to it. A
button press goes from a station screen to a method on a ship system, then to the
host, which checks that the sender really holds that station before acting. The
result comes back to everyone. Each system lists what it shares in `synced()`, so
sharing something new means adding a variable and putting its name in that list.

If you change any function marked `@rpc`, or where the turrets can aim, raise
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

Add `--port=9000` to use another port.

## Good to know

- If the host leaves, the mission ends for everyone.
- There is no voice chat. Use Discord or similar alongside it.
- It uses the Compatibility renderer so that it runs on older laptops. It looks
  the same in Forward+.

The font is Chakra Petch, under the SIL Open Font License (`assets/fonts/OFL.txt`).
The models, sounds and shaders were made for this project.
