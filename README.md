# FS25_CornStalkSpread

**Corn Stalk Spread** - chopped straw and corn stalks are left on the field as real material when the combine's chopper is on.

- Corn: most of the stalks drop right at the header as it cuts, and the rest is spread evenly behind the combine.
- Other crops: chopped straw is spread evenly in a 5 m wide strip behind the combine.
- Same material and amount the combine would put in a swath, so the straw can be raked and baled.
- The chopper's normal ground textures still apply.
- Mulchers leave the straw lying, so you can combine, mulch and then rake it into a windrow.
- Raking harvested corn ground clears the residue look the corn head leaves behind.
- Works with any combine, header, rake and mulcher, base game or mod, and in multiplayer.
- Available in 11 languages: en, de, fr, es, it, pl, cz, ru, br, nl, tr.

## How to use

- Harvest with the combine's chopper on (straw swath off). With the swath on, the combine lays its normal swath and the mod does nothing.
- The first time you harvest a crop on a map, the header drop starts a few seconds late while the mod learns how much straw your combine makes. Exit to the menu once and the learned amount is saved, so after that the header drop starts with the first cut.
- When the header leaves the crop, it stops dropping. Straw still in the combine comes out the back.
- For a windrow of corn stalks: combine, mulch, then rake. The straw stays on the ground through the mulcher and the rake gathers it.
- Raking harvested corn without mulching first clears the corn head residue look under the rake. The ground then shows no crop in the field info.

## Console commands

Open the console with the `~` key. If it doesn't open, set `<controls>true</controls>` under `<development>` in `game.xml` in your `FarmingSimulator2025` folder.

- `csDebug`: show the drop lines. Green is the header, orange is behind the combine, blue is the rake area.
- `csHeaderShare 0.6`: change the header share for this session.
- `csReload`: reload the settings file.
- `csStats`: straw per cut area with the swath on and with the chopper on, and what the mod dropped. `csStats reset` clears it.
- `csProbe`: print the field layers under the camera.
- `csClearTest spray` / `csClearTest crop`: test only. Clears one layer in a 4 m square under the camera. Back up your save first.

## Settings

The settings are in `modSettings/FS25_CornStalkSpread.xml` in your `FarmingSimulator2025` folder. The file is created the first time you start a save with the mod. Run `csReload` after changing it.

- `headerShare` (0.7): part of the corn stalks dropped at the header. The rest goes behind the combine.
- `headerCrops` (MAIZE): crops that use the header drop, comma separated.
- `spreadOtherCrops` (true): spread chopped straw behind the combine for all other crops.
- `rearWidth` / `rearDepth` (5 / 2): size in metres of the strip behind the combine. `rearWidth` 0 uses the combine's own chopper area.
- `rearSegments` (8): number of sections the rear strip is split into.
- `headerSegmentsPerArea` (4): number of sections along the header. Raise it to 6 or 8 for very wide corn heads.
- `mulcherKeepsStraw` (true): mulchers leave straw piles on the ground.
- `rakeClear` (true): rakes clear the residue look on harvested ground of the crops in `rakeCrops`.
- `rakeCrops` (MAIZE): crops whose harvested ground a rake clears, comma separated.
- `debug` (false): draw the drop lines.

The `<learned>` section at the bottom holds the straw amounts the mod has learned for each map and crop. Leave it in. If it is removed, the mod learns them again.

## Works with

- **Any combine and header,** base game or mod. No vehicle changes needed.
- **Any rake and mulcher.**
- **[TR] Chopper Straw:** don't use both at once, or the straw is dropped twice. The mod writes a warning to `log.txt` when both are active.

## Download and install

1. Open the [latest release](https://github.com/jhome16/FS25_CornStalkSpread/releases/latest) and download `FS25_CornStalkSpread.zip`.
   Direct link: https://github.com/jhome16/FS25_CornStalkSpread/releases/latest/download/FS25_CornStalkSpread.zip
2. Put the zip file, without unzipping it, in your mods folder:
   - Windows: `Documents\My Games\FarmingSimulator2025\mods`
   - Mac: `~/Library/Application Support/FarmingSimulator2025/mods`
3. Start the game and enable the mod in your savegame.

Do not use "Code > Download ZIP" on this page. That zip has an extra folder level and the game will not load it.
