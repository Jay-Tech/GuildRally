# Publishing Guild Rally on CurseForge

## Before you upload
1. Test it in game with at least one guildmate (checklist below).
2. Take 2-3 real screenshots: the list with a run open, and the request form.

### Test checklist (two people, same guild, both with the addon)
- [ ] `/rally` opens the window with no red error text. (`/console scriptErrors 1` shows errors.)
- [ ] The minimap button shows, opens the window, and can be dragged around the edge.
- [ ] Person A posts a dungeon run. Person B sees it within a few seconds.
- [ ] B signs up. A sees B in the slot, and "Still needed" goes down.
- [ ] A posts a quest from the quest log. B sees whether they have that quest.
- [ ] A clicks Invite group. B gets the invite.
- [ ] B logs out, A changes something, B logs in. B sees the change within about 30 seconds.
- [ ] A posts with "Also post it in guild chat" ticked. It appears in guild chat.
- [ ] `/reload` keeps your requests.

## Create the project
1. Sign in at https://authors.curseforge.com, click **Create A Project**, choose **World of Warcraft**.
2. Fill in:
   - **Name:** Guild Rally
   - **Summary:** see below
   - **Logo:** `GuildRally-logo.png` (square; the minimum is 400x400)
   - **Class:** Addons. **Category:** Guild, plus a group/dungeon category if offered
   - **Description:** see below, with your screenshots
   - **License:** MIT matches the included LICENSE.txt. Pick another if you like, but change that file too
3. Click **Create**, open **Files**, click **Add File** and upload `GuildRally-0.3.0.zip`.
   - **Game version:** WoW Forever 1.60.1
   - **Release type:** Beta until your guild has used it for a while
   - **Changelog:** paste CHANGELOG.md
4. Saving the file sends it to moderation. That takes from a few minutes to three workdays.

## Rules that get addons rejected or removed
- CurseForge rejects descriptions that are too thin, or that say it's "for my guild" or "for my friends".
- Blizzard requires addons to be free, with readable code, and with no ads or donation requests in the game.

## For later updates
Raise the version in both `GuildRally.toc` and `Core.lua`, add to the changelog, zip, then use **Add File** (not "Add Additional File"). If Blizzard changes the game's interface number, update `## Interface: 16001`.

---

## Summary (paste)
Request dungeon runs, quest groups and guild events. Members sign up by role, and everyone sees who's in and what's still needed.

## Description (paste)
**Guild Rally is a shared request board for your guild, inside WoW Forever.** Post a dungeon, quest or event, let guildmates sign up, and see at a glance which spots are still open.

### Dungeon runs
- Covers WoW Forever's dungeons and wings, including the nine new ones, with the ones for your level listed first
- Set how many tanks, healers and DPS you want, for anything from a duo to a 40-player raid
- Start now or schedule up to a week ahead, shown in each player's local time

### Quest groups
- Pick a quest from your quest log or type any name
- Guildmates see whether they have the quest
- Take anyone, or ask for specific roles

### Guild events
- Name it anything: a raid, a world boss, a fishing contest
- Up to 40 sign-ups, open to everyone or by role

### Sign-ups
- See everyone who has signed up, with class, level and role, and a clear "Still needed" line
- When a role is full, extra players go on standby and move up automatically if someone leaves
- The leader can add guild members who don't have the addon, remove people, and invite the group with one button
- Post what you still need to guild chat with one click
- Optional alerts for new runs at your level, and a reminder 15 minutes before a run

### Good to know
- Everyone who wants to see the board needs the addon and must be in the same guild
- Requests are shared through hidden guild addon messages. Members who log in later catch up from anyone online who has the addon
- The game blocks addon messages during dungeon fights, so changes made then are sent afterwards
- Trial accounts can't send addon messages

### Commands
- `/rally` - open or close the window
- `/rally new` - request a dungeon run
- `/rally quest` - request a quest group
- `/rally event` - create a guild event
- `/rally minimap` - show or hide the minimap button
- `/rally sync` - ask the guild for the latest requests
