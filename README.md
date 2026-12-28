# Guild Rally

A World of Warcraft: Forever addon by Taco Publishings. Request dungeon runs, quest groups and events in your guild, sign up by role, and see what each group still needs.

![Guild Rally](docs/screenshots/Listing.png)

## Install
Copy the inner `GuildRally` folder (the one with `GuildRally.toc`) into `World of Warcraft\_forever_\Interface\AddOns` and restart the game.

## Commands
- `/rally` - open or close the window
- `/rally new` - request a dungeon run
- `/rally quest` - request a quest group
- `/rally event` - create a guild event
- `/rally minimap` - show or hide the minimap button
- `/rally sync` - ask the guild for the latest requests

## Files
- `GuildRally/` - the addon. Zip this folder for CurseForge
- `docs/` - publishing guide, logo and screenshots

## Release
Raise the version in `GuildRally/GuildRally.toc` and `GuildRally/Core.lua`, and add to `GuildRally/CHANGELOG.md`.

MIT license.
