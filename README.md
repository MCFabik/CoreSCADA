# CoreSCADA

Industrial control room decoration blocks and CC:Tweaked SCADA drive integration for Minecraft (NeoForge).

## Features
- Decorative control room hardware (server racks, slanted console panels, and drive-style blocks)
- SCADA drive media that mounts role-based Lua installers (`startup.lua` + role script)
- Local computer installation flow (`corescada/` directory with local config and runner so settings persist after ejecting the disk)

## Requirements
- Minecraft `1.21.1`
- NeoForge `1.21.268`
- CC:Tweaked `1.122.0`

## Usage
1. Insert a CoreSCADA drive into a CC:Tweaked Disk Drive and boot the computer.
2. Complete the first-boot setup (facility, unit, peripherals, channel).
3. Install locally to `corescada/` and eject the disk when ready.

## Disclosures & Credits
- AI was used to assist with parts of the Java/Lua code and project descriptions; all code and assets were manually reviewed, adapted, and tested.
- Textures were adapted and edited from [CC: Industrialized](https://modrinth.com/resourcepack/cc-industrialized) by **6ixB** (licensed under **CC-BY-4.0**), which permits derivative redistribution with attribution.
