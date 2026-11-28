# Charter – Guild roster and officer tools (WoW Forever)

Guild roster, alts, join and rank history, and an officer change log for **WoW: Forever**, shared between guildmates who run Charter.

Charter is one window for the whole guild. Players get a profile and a clear view of who's who. Officers also see a log of every change, and get join dates and officer notes that don't depend on the game's notes.

## Features

**For everyone**
- A roster you can search by name, rank, zone or Discord name, with filters for online members, mains only and inactive members.
- A member card with rank, join date, last seen, Discord name, role and usual play times.
- Mains and alts. Mark one of your characters as your main and your other characters on the same account link to it automatically when you log in on them.
- Your profile (Discord name, role, play times) is shared with your guildmates. Your alts use the same profile.

**For officers**
- A change log: joins, rejoins, leaves (and who removed someone, when the game says), promotions and demotions, level 60s, returns from inactivity and name changes.
- Join dates and rank history for every member, filled in from the game's guild event log where possible.
- Officer notes kept in Charter, shared only with officers.
- Set a member's main, correct join dates, and export the roster or the log for Google Sheets or Excel.

**How sharing works**
- Data travels between guildmates running Charter over the game's guild addon channel. There are no external servers.
- Officer notes only travel over the officer channel.
- The newest change wins. A join date an officer sets by hand is never overwritten by an automatic one.
- WoW Forever doesn't allow addon messages inside instances, so Charter waits and catches up when you leave.
- Charter only logs that someone left after two full roster reads agree, so a partial roster from the server can't create false departures.

## Commands

- `/charter` or `/ch` - open or close the window
- `/charter scan` - read the guild roster again now
- `/charter sync` - ask guildmates running Charter for their data now
- `/charter probe` - print what guild data the game gives addons (useful when something looks wrong)
- `/charter debug` - toggle extra chat messages

You can also open Charter from the addon button next to the minimap.

## Install

1. Put the `Charter` folder in `World of Warcraft\_classic_beta_\Interface\AddOns`.
2. **Fully quit and restart the game.** Forever doesn't load new addon code on `/reload`.
3. If it shows as out of date, tick "Load out of date AddOns".
4. Type `/charter`. The first roster read saves your guild as it is now; changes from then on appear in the log.

Created by MythicAutopsy @ The Monsoon Brigade (Alliance PVE Server)

Interested in joining Singapore's Largest WoW Forever Community? Join our Discord here: https://discord.gg/WsKde39nX4
