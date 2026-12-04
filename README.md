# Ten Thousand Sunsets

A Souls-like set in a mythic Japan where the sun has not set for three hundred years. This is the playable prototype: a corner of the Ashigara Paddies, with the Night-Bearer, husk enemies, a Shade Shrine and the first boss, the Scarecrow Lord.

**Play it**

- **In your browser:** https://sugnauk.github.io/Souls/ (keyboard and mouse or a gamepad; a desktop browser works best)
- **Download for Windows or Linux:** the [latest release](https://github.com/sugnauk/Souls/releases/tag/latest)

Every push to `main` rebuilds both automatically with GitHub Actions (`.github/workflows/build.yml`). The downloads use Godot's Forward+ renderer, with volumetric sunbeams, fog shafts, ambient occlusion and water reflections. The browser build uses the web-compatible renderer, so it has none of those and looks flatter.

Everything is built in code: placeholder low-poly models, and sounds synthesised at startup. There are no art or audio files.

## What's in it

- **Combat with weight.** A 3-hit light combo with a heavier finale, a heavy attack you can hold to charge, a dodge-roll, block and perfect deflect, posture breaks and finishing strikes. Every hit has its own freeze, camera punch, zoom, sparks, slash streak, sound and controller rumble.
- **Sunlight as gameplay.** Direct sun fills your Heat bar; shade cools you. The great camphor tree's long evening shadow shelters the Shade Shrine. The Night Box opens a few seconds of moonlight that slows enemies, makes them take more damage and silences the cicadas.
- **The Souls loop.** Enemies drop Dusk Embers. Die and you dissolve into light, leaving your embers where you fell; reach them before dying again or they're gone. Rest at the Shade Shrine to heal, refill the Night Box and level up, but resting brings the husks back.
- **The Scarecrow Lord.** A giant in the tall rice to the east, with sweeping combos, a ground slam you must roll through, a charging lunge, and a second phase where his straw catches fire.
- **An evening world.** Swaying grass, a bamboo grove, paper lanterns, falling leaves, light motes in the shade, rice terraces that mirror the sky, and Mount Hinokura on the horizon against the sun. Evening cicadas and wind, with taiko drums for the boss.

## Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Start (title screen) | Any key | Any button |
| Move | WASD or arrows | Left stick |
| Sprint | Hold Shift | L3 |
| Dodge-roll | Space | B / Circle |
| Light attack (3-hit combo) | Left mouse or J | RB / R1 |
| Heavy attack (hold to charge) | K or mouse back button | RT / R2 |
| Block (tap just before a hit to deflect) | Hold right mouse or L | LB / L1 |
| Lock on | Tab or middle mouse | R3 |
| Open the Night Box | F | Y / Triangle |
| Rest at the Shade Shrine | R | X / Square |
| Level up while resting: Vigor / Endurance / Strength | 1 / 2 / 3 | D-pad left / up / right |
| Show controls | H | |
| Show frame-data readout | F2 | |
| Switch 64-bit / full resolution | F1 | |
| Restart | F5 (desktop only; in a browser F5 reloads the page) | |

## What to try

- **Deflect.** Press block just as a sword comes down. The ringing *kin* and the gold sparks are the goal. Deflects and hits fill an enemy's posture bar; when it breaks, press attack for a finishing strike.
- **Read the telegraphs.** A **gold flash** means a normal attack: block, deflect or dodge it. A **red flash, a sharp ring and "!"** mean a perilous attack: it can't be blocked, so roll through it.
- **Charge a heavy.** Hold heavy and the blade glows; release for a lunging strike that staggers even the boss.
- **Use the shade.** Fight in the shadows of the tree, the wall, the farmhouse and the bamboo to keep your Heat down.
- **Fight the Scarecrow Lord** in the tall rice to the east (right and down from the start). Level up first.

## Where to tune things

All the numbers are named constants near the top of the scripts:

- `scripts/player.gd`: movement, dodge timing and invincibility frames, deflect window, input buffer, stamina, Heat, **frame data for every attack** (`ATTACKS`) and **how hard each kind of hit lands** (`IMPACT`).
- `scripts/husk.gd`: enemy and boss attacks with their wind-up times (`MOVES`), health, posture, speed and ember rewards.
- `scripts/corner_camera.gd`: camera angle, distance and field of view for play, the title screen and resting.
- `scripts/main.gd`: sun height, fog, colour grading, the level layout, grass and particles.
- `scripts/sfx.gd`: every sound, as a small synthesis recipe.

## Files

| File | What it does |
| --- | --- |
| `scripts/main.gd` | Builds the level, light, life and controls; title screen, banners, embers, boss music, hit-stop |
| `scripts/player.gd` | The Night-Bearer: movement, combat, Heat, Night Box, embers, levelling, death |
| `scripts/husk.gd` | Husks, gilded husks and the Scarecrow Lord |
| `scripts/corner_camera.gd` | Fixed corner camera, title and rest shots, impact punch and zoom |
| `scripts/hud.gd` | Bars, banners, title, rest menu, vignettes, flashes, embers |
| `scripts/sfx.gd` | Procedural sound effects, ambience and drums |
| `scripts/fx.gd` | Sparks, light motes, dust rings, slash streaks, dissolving into light |
| `scripts/trail.gd` | Sword trails |
| `scripts/figure.gd` | Placeholder low-poly characters |
| `scripts/game.gd` | Shared state |

## Screenshot showcase

The game can play a short scripted fight and save screenshots, which is useful for checking changes:

```
./TenThousandSunsets.x86_64 -- --showcase=/path/to/folder
```

## Known simplifications

- Hits use a range-and-arc check in front of the attacker, not traced sword hitboxes.
- Animation is procedural (rotating body parts); there are no rigged models yet.
- The browser build has no volumetric light, ambient occlusion or reflections.
