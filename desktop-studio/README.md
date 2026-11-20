# Epicast Desktop Studio

Open **Open Epicast Studio.cmd** to launch the Windows application. It starts on Druid / Restoration. The class and crest menus switch among all nine Forever classes, their 27 spellcasting slots and the two resource slots. The six shipped Druid and Mage crests have painted artwork. Other slots can host game effects.

## Use the Studio

- **Effect Library** searches the shipped catalogue by name, model path or FileDataID. Preview a model and add it as an effect layer.
- **Artwork Config** uses the addon's layer order, locked artwork, placement and playback fields, quick bind mode and spell-mapping gears. It supports one spell driving several layers and multiple triggers per binding.
- **Action bar** has eight slots per specialization. Click **+** to add a spell or right-click an occupied slot to replace or clear it. Choose a class starter, a spell from the crest's waiting room, or enter a custom spell name and ID. Set a simulated cast time, channel and tick interval, instant success, buff, or proc duration. Click the assigned button to fire it. Buffs and procs can overlap a cast. **Interrupt** stops the current cast or channel.
- **Game view** shows the selected crest at its game position and size with the action bar available. **Back to Studio** restores the editor. **F11** toggles fullscreen.
- **Game scale…** imports the current crest's placement, facing, size and physical pixels per UI unit. Open Artwork Config in WoW on the same crest, run the displayed command, and paste its unsent chat draft into the desktop dialog. The selected crest must match. Manual entry is also available. For a fullscreen comparison, use Game view and F11 on the same display at the game's resolution.
- **Compare an effect with WoW…** in the scale dialog measures the chosen layer's center relative to the art and the width of its ModelScene and artwork. It reports desktop minus game in physical pixels. Compare at rest for motion-following layers. A zero difference establishes registration of the viewport. Differences inside that viewport can still come from particle simulation, materials or lighting.
- The square action slots, spell icons, casting-bar frame, interface font, panel buttons, tabs and check marks load from the installed Forever client. The cast bar fills during a cast, drains during a channel and clears on interruption. New slots use the public client tables for the specified spell rank's base timing. Player haste, talents and server hotfixes can alter that timing in game. Right-click an existing slot to edit its simulation time.
- **Save session** persists crest edits in the Windows application data directory for Epicast Desktop Studio. Action-bar assignments and calibration save when their dialogs are confirmed. **Copy crest bake** exports the actual addon bake format. The startup layout uses the existing offline renderer's cached placement snapshot when present, with desktop edits taking precedence. The status line identifies the snapshot date. Runtime access to the game installation is limited to its local asset archives.

## Rendering

The controls and action bar are native Qt widgets. Lupa executes the shipped addon modules in TOC order with a desktop adapter for the FrameXML widgets, clock and player signals. The same Lua handles authoring, camera and actor placement, selection of size-specific CAS textures, sprite frames, contact-shadow patches, artwork bindings and layer order. The asset service indexes the active local Forever CASC product and verifies model dependencies on demand.

The embedded GPU surface uses the project's calibrated WebWowViewerCpp renderer and a WebGL 2 compositor. On the test workstation Qt used ANGLE / Direct3D 11 on the RTX 5090. Effects render to individual GPU targets at viewport resolution and composite among the artwork segments. Registration and size can be tested numerically. Blizzard's world renderer, its shaders and its particle timing still require an in-game visual comparison for any particular effect.

Desktop simulation submits the current Lua tick's model poses, camera and crest artwork together. A spell that arrives during initial model loading waits for readiness. Repeated successes restart the local animation sequence and preserve model-global clocks. Desktop effects use the addon's white ambient light and zero directional light. Each offscreen target covers the visible physical-pixel intersection of the original ModelScene with the preview.

Spell names, icon IDs, cast times and duration indices come from the public SpellName, SpellMisc, SpellCastTimes and SpellDuration sections in the local client. The reader recognizes the Forever 70959 layouts and checks their hashes. A missing spell or unknown layout leaves manual spell assignment available. Name lookup chooses the lowest matching ID with an icon. Enter an exact spell ID to specify a rank. [WoWDBDefs field definitions](https://github.com/wowdev/WoWDBDefs/tree/master/definitions)

## Set up another Windows checkout

Install the repo's Node dependencies in the Epicast root and under `prototypes/renderer` using `npm ci`. Prepare the renderer as described in [the renderer setup](../prototypes/renderer/README.md), including **Build-Renderer.ps1** with this branch's framebuffer changes. A working native build on this workstation is already prepared. Set `EPICAST_GAME_ROOT` if the Forever client is installed somewhere other than `D:\World of Warcraft`.

From this directory with Python 3.13 x64:

```powershell
py -3.13 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe test_desktop.py
```

The desktop integration check opens a temporary session, exercises Restoration spell responses, verifies 1:1 sizing and game-view placement, checks real effect pixels on the GPU, and tests class switching, spell assignment and bake persistence. See the [renderer dependency notices](../prototypes/renderer/THIRD-PARTY.txt).
