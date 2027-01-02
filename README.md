# OneShip

A 3D co-op game for up to five players in a universe without an end. Everyone is on the
same ship, and each person runs one station: Pilot, Gunner, Engineer, Comms or Power.
Go wherever you like: dock at space stations, take jump gates, or let the hyperdrive
throw you 10,000 km away. There is no finish line. See how far you get before the ship
is lost. On the way you may get into an ion storm, meet a warship that is three kilometers
long, or see something very large glide past in the fog. Do not shoot at that. And wherever you
dock, there is a bar.

Made for **Godot 4.8**.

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
not have Godot, send them the exported game, see below.

**Same network:** this works as is. Allow Godot through the firewall if asked.
**Over the internet:** forward UDP port 7777 on the host's router, or put everyone
on a VPN such as Tailscale and use the host's VPN address.

With fewer than five players, move between empty stations with F1 to F5. Smaller
crews meet smaller groups of other ships. If you press the key of a station that is
taken, its holder is asked to switch, see below. Players can also join in the middle of a mission.

## Play without Godot

Every push to `main` exports the game for Linux, macOS and Windows, each for x86_64 and for arm64. To get
one of these, open **Actions** on GitHub, choose the newest run of **Export**, and click a file under
**Artifacts** at the bottom of its page. You have to be signed in to GitHub for that. The files stay there
for 90 days.

Most computers need x86_64. The ones for arm64 are for Macs with an Apple chip, and for computers with
Windows or Linux that have an ARM processor.

Nobody has signed these games, so Windows and macOS warn about them the first time. On Windows, click **More
info** and then **Run anyway**. On a Mac, try to open it once, and then choose **Open Anyway** in **System
Settings > Privacy & Security**.

To export it yourself, use **Project > Export** in Godot.

## Settings

They are on the home screen and in the menu (Esc). Every setting has a **Reset** button
that puts it back to its default, and a tip that shows up when the mouse rests on its name.

- **General:** volume, mouse, and **Menu size**, which makes all menus smaller or larger. The
  control panels on the ship always fill the window. On a laptop with Linux there is also
  **Trackpad**, see below.
- **Display:** window mode, monitor, V-Sync, frame rate limits, brightness, a frame rate
  counter, the renderer and, on Linux, the display server.
- **Graphics:** one **Quality** level for all of it, or each part by itself: 3D resolution,
  smooth edges, shadows, fog, glow, model detail, effects, space dust, and how often the
  instruments are drawn again.

**If the game is slow:** choose a lower Quality first. After that, a lower 3D resolution
helps the most for the Pilot. The control panels of the others stay sharp either way. For
those, set Model detail to Low, which gives them a simpler light.

**On Linux:** *Exclusive full screen* is the quickest, because the desktop's compositor
stays out of the way. On a Wayland desktop, try Wayland as the display server. If the
settings say that the processor has to draw everything, the driver of the graphics card is
missing. For AMD and Intel it is part of Mesa.

**With a trackpad:** Linux switches it off for as long as a letter key is down, so that the palm of your
hand does not move the mouse while you write. That way nobody can hold W and steer at the same time. So
the game turns that off during a mission. It turns it back on when you go to another window, after the
mission, and when the game ends, in whatever way. It knows how to do that on GNOME, KDE, Cinnamon, MATE,
sway and Hyprland, and on every desktop that uses X11, like Xfce. On any other, look for *Disable while
typing* in its settings. On Windows, set the *Touchpad sensitivity* to *Most sensitive* in the settings
for the touchpad.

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
| **Pilot** (F1) | Steer, dodge, dock at stations, fly into jump gates, fire the mini gun | Mouse or arrows steer, X or middle click centers the stick, W/S throttle, A/D roll, left click or F mini gun, Shift boost, Space brake |
| **Gunner** (F2) | Aim the turrets and torpedoes, manage the shields | Mouse aims, left click fires, right click or F torpedo, Q switches between the top and bottom turret, Shift zoom, W/A/S/D strengthen one shield, X balance, R raise or lower, Tab frees the cursor for the buttons |
| **Engineer** (F3) | Weld the hull, cool and restart the engines, jump with the hyperdrive | W/S or 1-6 choose, Space weld, hold Q/E to vent an engine, R restart, J jump, drag the hologram to turn it |
| **Comms** (F4) | Find stations and gates, scan contacts, mark targets, ping places, keep the map, watch out for ion storms | W/S choose, A/D, wheel or drag the knob to tune, 1 send to helm, 2 send to gunner, right click ping any place, 3 ping what is selected, 4 clear all pings, Z sensor scope, X world map, C ion map. Drag any of them to turn it, R puts it back. On the world map: Shift and drag or the middle button moves it, a double click puts something in the middle, wheel or Q/E zoom, F show everything. On the ion map: wheel or Q/E move the disc up and down |
| **Power** (F5) | Share out the reactor's power, reset breakers | A/D choose a role, W/S give or take power, Q/E reactor output, arrows type a code |

Everywhere: **G takes one bar of power from the Power station's own share**, V switches stations
with another player, H hides the key list, Esc opens the menu. Every button on the control panels
has a key as well.

**The control panels are solid.** The caps go down when you press them, with the mouse or with
their key.

The plate along the top of a station shows who is where and how much power they get.
Click a station there, or press its key, to move to it. The Pilot has the same on a panel
in the cockpit, overhead, and moves with the keys. When you come back to the Power station, the bar
that you chose last is still chosen.

**Switching with somebody:** if there is already a player at the station that you want, your own
station lights up on their plate, with *Press V to switch* on it. They have 15 seconds to do that. If
you do not want to wait, hold V down for three seconds, and the two of you switch whether they like it
or not. While you do, the station that you have asked for fills with light on your own plate. Should
it become free in the meantime, it is yours. There is no such plate while the ship is docked, so what
V does is at the bottom of the screen there, next to the other keys.

**Steering:** the stick stays where you leave it, and the ship keeps turning until
you move the mouse back or center the stick.

**Flying:** there is no friction in space. The engines push the ship the way its nose
points, and it keeps going at the same speed, in the same direction, until they push
again. Turning only points the nose somewhere else. Take the throttle back to zero to
coast, and hold Space to fire the engines against your course until the ship stands
still. There is no top speed, so start braking early. Shots keep the ship's speed.

**Space stations:** every station has an opening with a barrier of energy in it. Fly
through the barrier, at any speed, and the station takes over and brings the ship in. Behind it
the doors slide shut, and then they push forward until they lie flat against the barrier.
Everyone sees the station from outside until the whole crew has queued for undocking: press Space for
that, and once more if you would rather stay. As soon as the last one is ready, it lets the ship go
again. In the meantime you can visit the bar, see below. Nothing can hurt the
ship in there, and whoever is after it gives up after a while. The station repairs everything:
hull, engines, shields, breakers and the reactor. Nothing has to cool down or load any more
either. Torpedoes still come from supply pods, and the hyperdrive keeps the charge that it has.

**The space bar:** press Enter while the ship is docked, at a station or at a titan. Everybody
decides alone whether to go. You walk around in there with W, A, S and D, look around with the
mouse, run with Shift, hop with Space, wave with Q and use things with E. Enter, or the door that
you came in through, leads back to the ship.

- **The guests** are always the same in the same bar, and all of you see the same ones. Talk to
  them. They only talk about themselves, so finding out what is around is still up to Comms.
- **The window** shows the docking bay with your ship in it. Its doors are shut, and small robots
  weld on the hull.
- **The bartender** is a robot and mixes six drinks. Click to drink. Most of them do something to
  you for a while. Milk helps.
- **The job board** hangs to the left of the door. The captain can take one job for the ship, and
  nobody else can. See below.
- The machines at the wall can be played, and the ship keeps the best score of its crew. Whoever
  stands still on the tiles of light dances.
- The ship waits for everybody. You can only queue for undocking while you are on the ship. There you see
  who is still missing and who is in the bar, and in the bar you see how many are ready.

**Jobs:** every board has one of each kind, with other numbers on every board:

1. Kill some drones, raiders or gunships.
2. Kill a kraken.
3. Collect some supply pods.
4. Scan some objects. What you have scanned before does not count.
5. Fly some kilometers. Jumps do not count.
6. Kill a drone nest.

Whatever anybody in the crew does counts from the moment when the captain takes the job. How far you
are is in the menu (Esc), and below the name of the dock while you are there. As
soon as the job is done, the ship does not have it any more, and the captain can pick the next one in any
bar. The captain can also give a job back with another click. If they take it again, it goes on from
where it was. As long as the job is about one type of ship, there is at least one of them in every group
that comes by.

**Titans** are warships, three kilometers long. Comms hears them as a huge echo from far away, and a
scan tells what it is. You can dock at a titan as well. It has three docking bays on each side, which
work like that of a space station, and a marker from Comms leads to the closest one. Titans never stop,
but they take along whatever is within 1400 m of them. So to the Pilot it is as if the titan stood still,
and the brake stops the ship right next to it. Titans never shoot first, and they forgive a stray shot.
After more than that, all their guns shoot back at whoever it was, and they do not let the ship dock
until 40 seconds after the last hit.

**Jump gates:** fly into the ring and you come out of another gate, hundreds or thousands
of kilometers away. That one always leads back.

**Hyperdrive:** it charges all by itself. That takes 60 seconds while the Engineer has 100% power,
longer with less and not as long with more. Without any power it waits, but it keeps what it has.
Once it is charged, the Engineer presses J, and it takes the ship 10,000 km away, the way its
nose points. Everybody hears a jump, but only the Pilot sees something of it: the ship goes through a tunnel
of light and comes out somewhere else. That is the same with jump gates.

**Other ships** fly around in small groups. They come from more than three kilometers away, and
most of the time they just fly past. Nobody out here wants anything from you. But as soon as the
crew shoots at one of them, the whole group is after the ship. Get away from them by docking or
jumping, or fight. The groups get larger and tougher with each of the first three jumps. Bumping
into somebody hurts both of you, but does not start a fight.

**Drone nests** are balls of machines around a glowing core, with 2 to 10 drones that swarm around
them. They send out a beacon like stations and gates. The drones leave everybody alone until
somebody shoots at the nest or at one of them. Then all of them attack, and the nest builds new
ones until it is destroyed. It takes a few torpedoes.

**Asteroids** break if you keep shooting at them, all of them. A small one takes five shots of the Gunner, one
that is 60 m across two dozen, and a giant of 250 m almost two hundred. Torpedoes do a lot more. Pieces fly off
when a third of it is gone and then again, so you can tell that it is not for nothing. What you have shot to
pieces stays gone.

**Asteroid clusters** are four to five kilometers across, and tens of thousands of asteroids are packed into
one, from small rocks to giants of 300 m. In there you can hardly see farther than a kilometer, and nobody gets
through in a straight line. Fly around the cluster, or take your time and look for the gaps, or let the Gunner
make some. Other ships keep out of it, unless they are after you.

**Ion storms** are clouds that are 200 km wide. They are full of bumps, and waves roll over them all the time, so no
two of them look the same. Two or three times in an hour, one comes up somewhere around the ship and drifts past
it, or right over it, which takes a few minutes. At its edge, the fog comes and goes with the waves. Inside, charged
particles in white and pink buzz and swirl around the ship like a swarm of insects, and lightning flashes in the fog. You
cannot see farther than 300 m, and every scan takes twice as long. The space around a storm is ionized, too, and
twice as much with every 5 km that it gets closer. So there is hardly anything to see on the ion map at
first, and then it goes fast. From 10% on, when the panel of Comms makes a sound, it takes about half a minute. Storms
fly at up to 600 m/s, so the safest way out is a jump.

**The kraken** is more than a kilometer long, and there is more than one of them. Each has a home
and swims in a wide circle around that. It stays there, no matter how far away you go, so you can
come back and find it again. Comms hears it as a huge echo from far away, and a scan tells what
it is. It minds its own business until somebody in the crew shoots at it. Then it
tries to eat the ship: it gets hold of it with its arms and pulls it into its beak, which is like
that of a squid. Nothing on board tells you what it is up to, so keep an eye on it. There are a
few ways out of that. Hurt it until it lets go. Let the Pilot boost away,
with extra power and an Engineer who vents the engines. Jump. Or get close to a station, a
titan or a gate, because it does not go there. When it has lost you, it goes home.

**Peaceful:** the captain can choose this difficulty in the lobby. Nobody ever fires at the ship
then, not even in self-defense. The kraken still bites.

**Pausing:** if you are the only player and the game runs on your own computer,
Esc freezes everything. With a second player, or on a server somewhere else, the
ship keeps flying while the menu is open.

### How the stations depend on each other

- **Fog:** everything is clear up to 800 m from the ship. After that it gets more and more
  blurry, and from 2 km on it is invisible. In an ion storm those are 120 m and 300 m. Only the
  sensors reach farther, if Comms has enough power.
- **Only the Pilot can really see out.** The Gunner has one small window that shows
  nothing but outlines, and not as far away as the Pilot can see: 1.4 km, or 210 m in an ion
  storm. The Engineer has a hologram and Comms a sensor scope, but no window at all, so call
  out what you see. Bearings on the Comms panel are the same numbers as on the scales in the
  Gunner's window.
- **The Pilot only sees what is about flying.** How the shields, the engines, the hull and the
  reactor are doing is on the panels of the others, so tell the Pilot. In the cockpit there is
  only who is where, and how much power everybody gets.
- **Space has three dimensions, and so do all maps.** The scope is a ball around the ship, the world
  map is as high as it is wide, and the ion map reaches just as far up and down. A line leads
  from everything to the disc in the middle, so you can see how far above or below it is. Drag
  a map with the mouse to look at it from another side. The Pilot's radar is a ball as well, and the
  arrows on the right screen point to where a place really is: away from you is straight ahead.
- **Comms can point out any place to the Pilot**, even an empty one. Press the right mouse button
  on the scope or on one of the maps. That picks a place on the disc. To set it above or below
  that, move the mouse up or down before you let go. The ping gets a number. The Pilot sees it in space, on
  the radar, on the compass and in the list on the right screen, with its distance. Five are
  possible at a time. A ping goes away when the ship gets there, after five minutes, or when
  Comms clicks on it once more in the same way.
- **The world map** shows everywhere the ship has been and how it got there. Stations, gates,
  drone nests and supply pods are on it once Comms has scanned them, even if the ship was there
  before that. Only asteroid clusters do not need a scan. What the ship has visited has a line
  below it. Click on a mark to read how far away it is and which way to steer: the heading is
  the number on the Pilot's compass.
- **The turrets turn with the ship.** Up in the Gunner's window is always where the roof of the
  ship is. When the Pilot turns, the ship stays where it is in the window and space moves past.
  The guns keep pointing the same way while nobody is there.
- **The guns cannot shoot through the ship.** In the Gunner's window the ship is a
  solid white shape, and the turret stops where it begins. Press Q to see whether the
  other turret has a clear shot.
- **Comms** is the only one who can find stations, gates and drone nests. They send out beacons that
  can be picked up from 8 km away, and the closest ones always can. A beacon does not tell
  what it is or where, that takes a scan. The crew recognizes what it has scanned when it
  comes back. Stations and gates also work without a scan if you just run into them.
- **Titans and krakens** do not send out anything, but they are so large that Comms hears
  their echo from four times as far away as anything else. The scope shows how long it is and
  which way it lies, and after a scan what it looks like.
- In the Gunner's window, whatever Comms has scanned is filled in, red if it is hostile
  and green if not, with its name above it. Comms can send any number of contacts to the
  Pilot and the Gunner at once, and sending one again takes it back. The Pilot's
  instruments follow the one closest to straight ahead. Only scanned ships show up on
  the Gunner's tracker and get a marker for where to shoot, and they take 30% more
  damage.
- **Red and green:** once Comms has scanned a ship, it is green everywhere while it is neutral, and
  red when it is hostile. Before that, nobody can tell.
- **Torpedoes** go where the turret points and chase whatever was closest to the
  crosshair, scanned or not. A blue diamond marks it if it has been scanned. If nothing
  is close, they go for the closest target Comms has marked, or for the first hostile ship they
  find by themselves. They can also stop torpedoes. Mind that the blast hurts everyone who is
  close, and starts a fight with them as well.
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

**All numbers that decide how the game plays are in one file: `config.gd`.** How large an ion storm is, how fast
titans fly, where the fog ends, how long the hyperdrive charges, how many drones a nest has, what every other ship can
do, and more than 200 others. They are sorted by topic, and each of them says what it is. Change one, save it, and
start the game again. What depends on it follows by itself: if the fog ends farther away, asteroids are built farther
away as well.

Everybody in a crew needs the same values. Whoever has others cannot join, and is told why.

For how things work and what they look like, look here:

| To change | Look in |
|---|---|
| How the ship flies | `ship/systems/helm.gd` |
| How the Pilot's mini gun works | `ship/systems/minigun.gd` |
| How power, heat and breakers work | `ship/systems/power_grid.gd` |
| How the turrets, the torpedo lock and the shields work | `ship/systems/weapons.gd`, `shields.gd` |
| How torpedoes find their target | `projectiles/torpedo.gd` |
| How welding, the engines and the hyperdrive work | `ship/systems/damage_control.gd`, `engines.gd`, `hyperdrive.gd` |
| How scans and pings work | `ship/systems/sensors.gd` |
| What all maps have in common: how they turn, lines, and small models of what is there | `ui/space_map/` |
| What goes on the world map, and how it is drawn | `game/chart.gd`, `stations/comms/world_map.gd` |
| The ion map | `stations/comms/ion_map.gd`, and `map_ions.gdshader`, `map_haze.gdshader` and `map_storm.gdshader` in `assets/shaders/` |
| What happens when the ship docks or jumps | `game/mission.gd` |
| How others come by, and what the ship remembers about titans and krakens | `game/encounters.gd` |
| When other ships get angry, how they fight and when they give up | `enemies/enemy.gd` |
| Where asteroids, stations, gates, pods, titans, krakens and drone nests are, and fog colors | `world/universe.gd` |
| How a drone nest looks after its drones | `world/drone_nest.gd` |
| How a cluster of asteroids is built | `world/asteroid_cluster.gd` |
| The pieces that fly off an asteroid | `effects/rubble.gd` |
| How ion storms come up, drift and ionize space | `world/ion_storms.gd` |
| The bumps and the waves of a storm | `bumps()` and `waves()` in the same file, and exactly the same in `assets/shaders/storm_shape.gdshaderinc`. How that looks on the maps is up to `map_storm.gdshader` |
| The charged particles and the lightning in a storm, and their colors | `world/storm_particles.gd`, `storm_motes.gdshader` and `storm_arcs.gdshader` in `assets/shaders/` |
| What stations are called and painted like | `world/space_station.gd` |
| How docking works and how the doors move, for stations and titans | `world/bay.gd` |
| What titans are called and painted like, and how their guns aim | `world/titan.gd`, `titan_guns.gd` |
| What the kraken does, and how it moves its beak and its arms | `enemies/kraken.gd`, `kraken_arms.gd` |
| The jobs on the board and what they say | `game/job.gd` |
| What counts for a job, and what happens when it is done | `count()` in `game/mission.gd` |
| Who may go to the bar, and what the others get to know about it | `game/shore_leave.gd` |
| The bar: its guests, drinks, what can be used, and what it sounds like | `bar/space_bar.gd` |
| The docking bay behind the window of the bar | `bar/docking_bay.gd`, and `bay()` in `tools/build_bar.py` |
| What the guests are called and what they say | `bar/small_talk.gd` |
| How they look and move | `LOOKS` and the rest of `bar/folk.gd` |
| How one walks | `bar/walker.gd` |
| The shape of the stations, the titans, the kraken, the drone nests, the bar and its guests | `build_station.py`, `build_titan.py`, `build_kraken.py`, `build_nest.py`, `build_bar.py` and `build_folk.py` in `tools/`, which need Python with numpy |
| The simpler asteroids that one sees from farther away | `tools/build_gravel.py`, which makes them from the others. Run it if you change one |
| The sounds of storms, titans, the kraken, the drone nests, the lock of the doors and the bar | `tools/build_sounds.py` and `build_bar_sounds.py`, which need Python with numpy |
| The view of the station while docked | `ui/docking_view.gd` |
| What can be set, the defaults and the quality levels | `autoload/settings.gd` |
| The settings on the screen | `ui/settings_panel.gd` |
| How the trackpad keeps working while keys are held down, on each desktop | `autoload/trackpad.gd` |
| How large each menu can get | `Most` of its `Menu` in the Inspector, see `ui/menu_scale.gd` |
| The version number on the home screen | **Project > Project Settings > Application > Config > Version** |
| How the fog gets thicker | `assets/shaders/fog.gdshaderinc` |
| Keys | **Project > Project Settings > Input Map** |
| A station's control panel | its folder in `stations/`, see below |
| The colors of the control panels | `ui/console/console.gd` |
| Their light, and how much of them is in the picture | `ui/console/panel_3d.gd` |
| The plate along the top of the stations, and the Pilot's overhead panel | `ui/crew_panel.gd`, `ui/station_tab.gd`, `stations/pilot/crew_page.gd` |
| The outlines in the Gunner's window | `stations/gunner/outline_view.gd`, `assets/shaders/outline_view.gdshader` |
| The white ship in that window, and how close to it the guns can aim | `stations/gunner/ship_shape_material.tres`, `ship/systems/firing_arc.gd` |
| What the Pilot sees during a jump | `stations/pilot/jump_tunnel.gd`, `assets/shaders/jump_tunnel.gdshader` |
| The head-up display and the cockpit's two screens | `flight_display.gd`, `radar_map.gd`, `radar_page.gd`, `nav_arrows.gd`, `nav_page.gd` in `stations/pilot/` |
| The cockpit's shape, buttons, and which lights blink | `tools/build_cockpit.py`, which needs Python with numpy. It tells you if something covers something else |
| The reactor's lightning | `stations/power/lightning.gd` |
| How every push to `main` is exported, and with which version of Godot | `.github/workflows/export.yml`, and `export_presets.cfg` for what is in **Project > Export** |

**Add another ship:** duplicate a scene in `enemies/`, choose its `Tactic` in the
Inspector, and list it in `ENTITY_SCENES` in `game/game.gd`. Then give it numbers in
`OTHER_SHIPS` in `config.gd`, and use its name in `PATROLS` in the same file.

**Add a number to the config:** write it down in `config.gd` with its type, like `const TITAN_LAMPS: int = 4`, and use
`Config.TITAN_LAMPS` wherever it is needed.

**Change the jobs:** their numbers are in `config.gd`, and their texts in `game/job.gd`. For another kind, add it to `Task` and to
the list in `at()`, and call `Game.current.mission.count()` on the host wherever the crew does something
for it. The board has room for six cards, see `_card()` in `bar/job_board.gd`. There is no reward yet.
What comes of a finished job would go into `count()` as well.

**Change the bar:** its walls, its furniture and its lamps are all in `tools/build_bar.py`. It also works
out where the light falls, which takes a few seconds, and writes down for the game where the lamps,
the seats and everything solid are. The symbols on the door in the corner are in `visitors()`. The game
says that there are fourteen, so if you add one, change that in `bar/space_bar.gd` as well.
To add another species, write a function for it in
`tools/build_folk.py`, then add its name to `ALIENS` and its colors to `LOOKS` in `bar/folk.gd`, and
what it says to `bar/small_talk.gd`. It gets the same bones as all others, so it knows how to sit, drink
and dance.

**Change a control panel:** open the scene of the station. Everything in its `Panel` is a flat
layout there, so you can arrange it like any other. In the game, each plate in it becomes solid
together with what is on it. `Bend` in the Inspector is how far a plate is turned towards the
player, and `Lift` how far it stands out. A new kind of control needs two functions: `_draw()` for
its letters and lights, as always, and `build()` for what is solid about it.
`ui/console/status_lamp.gd` is a short example, and `ui/console/panel_module.gd` has everything
that `build()` can use.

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
The same goes for every single one of the asteroids in a cluster. Only the numbers of those that have been shot
to pieces are sent.

The seed also says where titans and krakens start and where the drone nests are. There are some of
each in a part of space that is 10 km wide, and always one of each where the crew starts. But they move,
get hurt and can be destroyed. So the host remembers them once the ship has been near: where they
are, how they are and whether they have been scanned. While they are more than 14 km away they
sleep. When the ship comes back, a titan is where it has got to in the meantime, and a kraken is
somewhere on its circle. See `game/encounters.gd`.

Groups of other ships and ion storms do not come from the seed. The host decides by chance when and
where they turn up, see `game/encounters.gd` and `world/ion_storms.gd`.

What is behind the ship is forgotten, but not where it was. `game/chart.gd` keeps the way that the
ship has come and what it has found, for as long as the mission lasts.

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
  more than 800 m away, add it there. Otherwise the fog hides it. How far one can see is
  a parameter that all shaders share, `visibility` in the project settings.
- **A shadow map has only so many pixels.** The closer they are together, the sharper the
  shadows, and that costs nothing. So every view of the ship tells the sun how far sharp
  shadows have to reach, see `sharp_until` in `world/sun.gd`.
- **A control panel has hundreds of shapes.** `ui/console/ink.gd` collects what is drawn, so that
  each instrument is drawn in one go, and `ui/console/solid.gd` does the same for what is solid,
  so that each plate is. What never changes goes on a layer of its own, see
  `ui/console/layer.gd`.
- **There are up to 80,000 asteroids in a cluster.** None of them is a node. They come in chunks: everything of one
  size in a part of the cluster is drawn in one go and is a single body for the physics. Only chunks within two
  kilometers are there, and only those within one are solid. Where an asteroid is can be worked out without
  knowing any other part of the cluster, so they are built one chunk after the other, a few in every frame, while
  they are still hidden in the fog. See `world/asteroid_cluster.gd`.
- **Nobody can tell how many triangles a distant rock has.** So every asteroid has four models, from 1280
  triangles to 20, see `SHARP` in the same file. Model detail in the settings decides from where on the simpler ones
  are good enough.
- **Large asteroids are as solid as they look,** bump by bump. There are only five shapes, and all that look the
  same share one. Small ones count as balls.
- **Nobody can read a number 144 times a second.** What a station shows on its
  instruments belongs in `read_instruments()`, which runs as often as the settings say.
  Only what has to move smoothly belongs in `update()`.
- **What can be worked out does not have to be sent.** The world comes from its seed, and
  shots fly by themselves once everyone knows where they started. The same goes for a titan,
  because it always flies straight on, and for the arms of the kraken.
- **The bar has 38 lamps, and none of them is a real one.** Their light is painted on the room in
  advance, see `tools/build_bar.py`. Shaders only work out the reflections, and how much light
  falls on those who move. The bar is a world of its own, with a copy of the docking bay and the ship
  behind its window. While you are in there, nothing else is drawn.
- **There can be thousands of asteroids.** Not every version of Godot has room for a shader value
  that is different for each of them. So how an asteroid turns follows from its size.

## What keeps it from flickering

- **Compatibility has room for 16 things with an `instance uniform`.** All others read whatever comes
  after that in memory. Explosions and the shield of the ship have some. Give everything else a material
  of its own, like the barrier of a docking bay in `world/bay.gd`.
- **It also adds up colors, and not light.** So something see-through that glows is much brighter there
  than with the other renderers, above all in front of something bright. See
  `assets/shaders/barrier.gdshader`.
- **Nothing gets drawn twice there.** Godot can fill in all distances first and the colors after that, but
  with some graphics cards the two do not match, and speckles appear. So that is off in the project
  settings. Only Forward+ still does it, see `autoload/settings.gd`.
- **Stripes of light sparkle when they are thinner than a pixel.** On stations they get darker before
  that, see `thinnest` in `assets/shaders/paint_with_lamps.gdshader`.
- **Two walls have to share all corners along the edge where they meet.** Otherwise one can see through
  between them now and then. `stitch()` in `tools/build_station.py` takes care of that.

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

In the bar, the host only passes on where everybody walks and what they order. The guests, the music and
even the dancing follow from the place and the clock of the mission, so they are the same for all.

If you change any function marked `@rpc`, a `synced()` list, what is written into a
message, where the turrets can aim, or how the world is made from the seed, raise
`PROTOCOL` in `autoload/net.gd`. Older copies are then refused with a clear message. Other
values in `config.gd` do not need that, because the host compares them with its own.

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

Nobody wants to wait for the kraken to test it. With `--meet=patrol,titan,kraken,storm,cluster`, or only
some of them, they are there soon after the mission begins. With `cluster`, the ship starts in front of the
closest cluster of asteroids:

```
-- --host --role=pilot --launch --meet=kraken
```

`MEET` in `config.gd` does the same without any arguments.

## Good to know

- If the host leaves, the mission ends for everyone.
- There is no voice chat. Use Discord or similar alongside it.

The font is Chakra Petch, under the SIL Open Font License (`assets/fonts/OFL.txt`).
The models, sounds and shaders were made for this project.
