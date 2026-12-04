# Ten Thousand Sunsets: combat and movement prototype

**Play it**

- **In your browser:** https://sugnauk.github.io/Souls/ (keyboard and mouse or a gamepad; a desktop browser works best)
- **Download for Windows or Linux:** the [latest release](https://github.com/sugnauk/Souls/releases/tag/latest)

Every push to `main` rebuilds both automatically with GitHub Actions (`.github/workflows/build.yml`).
The downloads use Godot's Forward+ renderer with real volumetric sunbeams. The browser build uses the
web-compatible renderer, which has no volumetric fog, so it has no sunbeams for now.

A grey-box Godot 4 prototype for testing how the Night-Bearer **feels** to move and fight. It's set in a small corner of the Ashigara Paddies, seen through the fixed corner camera with the 64-bit look. Everything is placeholder geometry built in code. There are no art assets.

## How to open it in Godot

1. Install **Godot 4.3 or newer** (the standard version, not .NET) from godotengine.org.
2. Unzip this folder, open Godot, click **Import**, and pick `project.godot`.
3. Press **F5** to play.

A gamepad is recommended, but keyboard and mouse work too.

## Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Move | WASD or arrows | Left stick |
| Sprint | Hold Shift | L3 |
| Dodge-roll | Space | B / Circle |
| Light attack (3-hit combo) | Left mouse or J | RB / R1 |
| Heavy attack | K | RT / R2 |
| Block (tap just before a hit to deflect) | Hold right mouse or L | LB / L1 |
| Lock on | Tab or middle mouse | R3 |
| Open the Night Box | F | Y / Triangle |
| Rest at the Shade Shrine | R | X / Square |
| Switch 64-bit / full resolution | F1 | |
| Hide frame-data readout | F2 | |
| Hide controls | H | |
| Restart | F5 (desktop only; in a browser F5 reloads the page) | |

## What to try

- **Run in circles in the empty field.** Starting, stopping and turning should feel instant.
- **Deflect.** Press block just as a husk's sword comes down. The gold "Deflect" spark is the goal. Three or four deflects break a husk's posture (the gold bar at the top when locked on). Then press attack to finish it.
- **Read the telegraphs.** A **gold flash** means a normal slash: block, deflect or dodge it. A **red flash with "!"** means a perilous thrust: it can't be blocked, so roll through it.
- **Use the shade.** Standing in direct sun fills the Heat bar. Shade (the camphor tree, the stone wall, the farmhouse, the lanterns) cools you down. At full Heat you're sunstruck.
- **Open the Night Box** in a fight: husks slow down, take 1.5× damage, and your Heat drops to zero for 4 seconds. You get 3 charges, refilled by resting at the shrine.
- **The gilded husk** (gold, on the right) has more posture and moves faster.

The readout at the bottom left shows your current move, its frame number, and whether it's in startup, active or recovery. Use it while tuning.

## Where to tune the feel

All the numbers are named constants at the top of the scripts:

- `scripts/player.gd`: run speed, acceleration, turning, dodge length and invincibility frames, deflect window, input buffer, stamina, Heat, and the **frame data for every katana attack** (`ATTACKS`).
- `scripts/husk.gd`: enemy attacks and their wind-up times (`MOVES`), health, posture, speed.
- `scripts/corner_camera.gd`: camera angle (`dir`), distance and field of view.
- `scripts/main.gd`: sun height (`SUN_ELEVATION`), fog and sunbeam strength, and the level layout.

## Files

| File | What it does |
| --- | --- |
| `scripts/main.gd` | Builds the level, sky, sun, sunbeams and controls, and owns hit-stop |
| `scripts/player.gd` | The Night-Bearer: movement, dodge, attacks, block and deflect, Heat, Night Box |
| `scripts/husk.gd` | Husk enemy behaviour, telegraphs and posture |
| `scripts/corner_camera.gd` | Fixed corner camera that follows the player |
| `scripts/hud.gd` | Health, stamina, Heat, charges, lock-on bar, frame-data readout |
| `scripts/figure.gd` | Builds the placeholder low-poly characters |
| `scripts/game.gd` | Shared state: hit-stop, camera shake, the Night Box sphere, sun direction |

## Known simplifications

- Hits use a range-and-arc check in front of the attacker, not traced sword hitboxes.
- Animation is procedural (rotating body parts), with no real rigged models yet.
- No sound yet. Audio adds a lot to feel, and the deflect *kin* is the next thing to add.
- The sunbeams use Godot's volumetric fog, which needs the Forward+ renderer (the project default).
