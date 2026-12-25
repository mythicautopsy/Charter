# Charter – Guild roster and officer tools (WoW Forever)

Guild roster, alts, join and rank history, and an officer change log for **WoW: Forever**, shared between guildmates who run Charter.

Charter is one window for the whole guild. Players get a profile and a clear view of who's who. Officers also see a log of every change, and get officer notes that don't depend on the game's notes.

## Features

**In the game's Guild tab**
- Hover a member to see Charter's details: main or alts, rank, Discord name and role, professions, whether they're in the Looking For Group tool, and notes.
- Right-click a member to open them in Charter or add notes.
- A Charter button on the guild window.

**Use it as your guild window**
- Turn on "Open Charter instead of the guild window" in Settings and the guild key (J) opens Charter. Or bind your own key under Options > Keybindings > AddOns > Charter.
- A Chat tab with guild chat (and officer chat for officers) and the message of the day.
- An Overview tab with the guild at a glance: headline numbers, members by rank, classes and levels, and the guild information.

**For everyone**
- A roster you can search by name, rank, zone, notes, Discord name or profession, with filters for online members, players in LFG, professions and inactive players.
- Alts grouped under their main: one row per player, expandable to show their alts.
- A member card with rank, last seen, profile, professions, alts, notes and rank history.
- Guild chat inside the window, kept between sessions, with what you missed while offline filled in by guildmates running Charter.
- A Professions tab listing everyone with each profession and what they can craft, with filters by quality (common to epic, plus enchants), a search to find who can make an item, and key cooldowns like transmutes and Mooncloth (recipes and cooldowns come from Profession Master, if you use it).
- A Raid Calendar tab for guild raids: an officer pastes the JSON from Raid-Helper's comp tool and everyone running Charter sees the raid in their own time zone, with its teams, groups, roles, who's online, and where they're placed.
- Mains and alts. Mark one of your characters as your main and your other characters on the same account link to it automatically when you log in on them.
- Your profile (Discord name, role, play times) is shared with your guildmates. Your alts use the same profile.
- Your professions and skill levels are shared automatically. If you use Profession Master, Charter also shows the professions and recipe counts it knows for guildmates who don't run Charter, refreshed each time you log in.
- See which guildmates are in the Looking For Group tool, and what they're looking for.
- Private notes on anyone, which only you can see.
- The game's public notes are shown and searchable.

**For officers**
- A change log shared between officers: joins, rejoins, leaves (and who removed someone, when the game says), promotions and demotions, level 60s, returns from inactivity and name changes.
- Rank history for every member, with who promoted or demoted them when the game says.
- Guild notes everyone can see, and officer notes shared only with officers. The game's own officer notes are shown too.
- Set a member's main and find unlinked characters. Charter suggests mains from public notes like "Alt of Kaelen" for you to confirm.
- Promote, demote and remove members from their card, and edit the message of the day, if your rank allows it.
- The Guild Master decides which ranks count as officers.
- Export the roster or the log for Google Sheets or Excel.

**How sharing works**
- Data travels between guildmates running Charter over the game's guild addon channel. There are no external servers.
- Officer notes and the change log only travel over the officer channel. Private notes never leave your computer.
- The newest change wins.
- WoW Forever doesn't allow addon messages inside instances, so Charter waits and catches up when you leave.
- Charter only logs that someone left after two full roster reads agree, so a partial roster from the server can't create false departures.
- Professions and LFG details come from guildmates who run Charter (professions also from Profession Master, if you have it). Guildmates without it show up in LFG only when you search the Looking For Group tool and they lead a listing.

## Commands

- `/charter` or `/ch` - open or close the window
- `/charter scan` - read the guild roster again now
- `/charter sync` - ask guildmates running Charter for their data now
- `/charter guild` - open the game's own guild window
- `/charter probe` - print what guild data the game gives addons (useful when something looks wrong)
- `/charter debug` - toggle extra chat messages

You can also open Charter from the addon button next to the minimap, or the Charter button on the guild window.

## Install

1. Put the `Charter` folder in `World of Warcraft\_forever_\Interface\AddOns`.
2. **Fully quit and restart the game.** Forever doesn't load new addon code on `/reload`.
3. If it shows as out of date, tick "Load out of date AddOns".
4. Type `/charter`. The first roster read saves your guild as it is now; changes from then on appear in the log.

Created by MythicAutopsy @ The Monsoon Brigade (Alliance PVE Server)

Interested in joining Singapore's Largest WoW Forever Community? Join our Discord here: https://discord.gg/WsKde39nX4
