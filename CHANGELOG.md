# Changelog

## 0.3.11

- New Raid Calendar tab for guild raids from Raid-Helper. An officer clicks Import, pastes the JSON from Raid-Helper's comp tool (or an event's sign-ups), and picks the date and time. Charter sends the raid to guildmates running Charter, so only one officer needs to paste. Pasting the same raid again updates it.
- Each raid shows its teams and groups (for example Team A, groups 1 to 4), every player in their class colour with an online dot, plus counts of tanks, healers, melee and ranged. Your own spot is highlighted, and the raid list shows which team and group you're in.
- Raid-Helper names are matched to guild members: "Nick <Character Name>", "Nick (Character Name)" or a first name that only one member has. Notes like "*sat only" are kept. Officers can right-click anyone not found and say which character they are; Charter remembers that for later imports.
- Click a player to whisper them (or their online alt); right-click for the usual menu.
- Officers can change a raid's time or remove it. Times are entered in your local time and every guildmate sees them in theirs.
- If you're in a raid starting within 12 hours, Charter reminds you at login with your team and group.
- Raids are kept for 14 days after they start.
- Officers can rearrange a raid: drag a player into another group, onto a player to swap them, or onto Bench. Groups hold 5. Changes go out to guildmates a few seconds after you stop. Alt-click takes a player out of the raid.
- "Add sign-ups" brings in the rest of Raid-Helper's sign-up list (bench, tentative, late, absent and anyone not placed) without moving anyone who's already in a group. Pasting a new comp into the raid sets everyone's group again.
- "Add player" adds a guild member by name.
- Officers can right-click a player in a raid to make them Raid leader, Main tank or Off tank (one raid leader and one main tank per team), and give each healer a tank to heal (or raid healing). Badges show next to names, with a summary of who leads, tanks and heals above the groups. Names with "(RL)", "MT" or "OT" in Raid-Helper are tagged automatically.
- Raid Calendar layout: a narrower raid list so the groups get more room; a shorter header with a countdown badge; each team card shows its tanks, healers, melee and ranged (red when a team is short on tanks or healers); offline players are faded; open spots in groups show as "empty"; a "not found" button highlights the players Charter couldn't match.
- Raids with 2 or more teams (up to 4 or more) get team tabs above the groups, plus "All teams". It opens on your team. Bench and the other sign-ups show on every tab. While dragging a player, hold them over a team's tab to open it and drop them into one of its groups. The screenshot shows the tab you're on.
- Share: "Copy a screenshot" is now first. It shows the raid full screen with the keys to copy it straight to your clipboard (Cmd+Ctrl+Shift+4 on Mac), so you can paste it into Discord without the Screenshots folder. "Save a screenshot" still saves it there.
- Charter now remembers each player's Discord account: when an import matches a sign-up by name, or an officer says who it is, the Discord id (and nickname, if they had none) is saved on the member and shared with the guild. Every officer's later imports find them, even when the Discord name doesn't match the character.
- Right-click a player in a raid: officers get "This is someone else..." to fix a wrong match, and anyone can pick "This is me" on their own sign-up.
- Invite button: invites everyone online in the team you're viewing (or the whole raid), making the party a raid when needed, then "Sort into their groups" moves people into the planned groups (a team's groups become raid groups 1, 2, 3 ...). Tells you who's offline or not found. For the raid leader or an assistant.
- Groups show small icons for the group buffs they bring: Shaman totems, Battle Shout and Leader of the Pack. Hover a group to see what's missing.
- Roster: players in a raid in the next week get a gold tag with their team. The member card shows the raid, when it starts and their group.
- Share > Screenshot for Discord: Charter shows the raid full screen (teams side by side with raid leader, tanks, healing, groups with spec icons, then bench and the rest) and takes a game screenshot, saved in World of Warcraft/_forever_/Screenshots to drag into Discord. If the game won't let Charter take it, the view stays up for you to take one yourself.
- Share > Copy as text: the raid as text to paste in your Discord raid channel (teams, groups, raid leader, tanks, healing, bench and the rest), with the time shown in each reader's own time zone.
- Players in a raid show their spec icon (or class icon) and, where the column is wide enough, their spec.
- Each team is its own card: Raid leader, Tanks and Healing (who heals whom, and healers not assigned yet) at the top, then the team's groups. Bench, players not placed and the other sign-ups have their own cards below.

## 0.3.10

- Roster shows online members only by default. The Online filter is replaced by "Show offline" to list everyone (Inactive still shows offline players on its own).
- Roster: the "Profession: all" filter is gone (the Professions tab covers it), so the list has a little more room.
- Overview: "The last 7 days" section is gone.

## 0.3.9

- Charter no longer prints "The game blocked Charter from using ..." in chat; it only shows with /charter debug on (and /charter probe still records the last one).
- Charter's chat keeps its history between sessions: the last 3 days (up to 300 messages) of guild chat, and officer chat for officers.
- Catch up on chat you missed: when you log in, Charter asks guildmates running Charter for what was said since you last logged off (up to 24 hours, 60 messages) and adds it under a "while you were away" line. Officer chat only comes from other officers. It can only fill in what someone with Charter saw while you were offline.
- Member cards have a Whisper button. If the member is offline but one of their alts is online, it whispers the alt.

## 0.3.8

- Charter's window now sits at the same level as the game's own windows (bags, character window and so on), so those can open on top of it; click Charter to bring it to the front.
- You can link items in Charter's chat: while typing there, shift-click an item (bags, character window, Professions tab and so on) to put its link in your message.
- Fixed: resizing the window by its bottom-right corner made it jump, especially on high-resolution (4K) screens. The top-left corner now stays put while you drag, and the window only redraws its lists once you let go.

## 0.3.7

- Roster: new Zone column showing where each guildie is (for a main, wherever one of their characters is online), or when they were last seen if they're offline. Click the heading to sort by zone. The guild list is a little wider to fit it; stretch the window sideways for more chat space.
- Professions tab: new Cooldowns entry under the professions, listing everyone with a key profession cooldown (Transmute, Mooncloth, Salt Shaker) and when it's ready, ready ones first. A member's recipe panel also shows their cooldown at the top. Cooldowns come from Profession Master and are read each time you log in.

## 0.3.6

- Links in Charter's chat work like the game's: click an item, recipe, quest or spell link to open it, shift-click to put it in your chat box, ctrl-click to try gear on. Hover a link to see its tooltip.
- Web addresses in Charter's chat (https://..., www..., discord.gg/...) are highlighted; click one to get it ready to copy, since WoW can't open websites.

## 0.3.5

- Professions tab: quality filters next to the search box (Common, Uncommon, Rare, Epic and Enchants). Click one to show or hide crafts of that quality; Charter remembers your choice. Rare and Epic are on to start.
- Professions tab: every craft Profession Master knows is now included, not only rare and epic ones, and the search looks through the crafts of the qualities you've chosen.
- Professions tab redesigned: professions on the left, the members with that profession in the middle (crafts of the chosen qualities counted in their colours), and on the right every recipe of the member you click, grouped by quality (Epic, Rare, Enchants, Uncommon, Common). Hover a recipe for the item's tooltip, shift-click to link it in chat. Right-click a member for whisper, invite and more.
- Search boxes on the Roster and Professions tabs have an x to clear them.
- Professions search finds who can make a recipe: it looks through every recipe (whatever the quality filters say), shows the matching recipe on each member's line, and lists the matches first in their recipe panel.
- Member cards count rare and epic crafts per profession.

## 0.3.4

- The guild key (J) opens Charter in combat too, instead of the game's guild window. With "Open Charter instead of the guild window" on, Charter now binds your guild window key straight to Charter (until you turn the setting off), so the key never opens the game's window. If you rebind the guild window key, Charter follows.

## 0.3.3

- Professions from Profession Master: if you have Profession Master installed, Charter reads the professions and recipe counts it knows for your guildmates each time you log in, so the roster, member cards, tooltips and profession filter show professions for people who don't run Charter. Professions shared through Charter (with skill levels) always come first. `/charter scan` re-reads them on demand.
- Member cards show how many recipes each profession has, and how many rare crafts, where known.
- New Professions tab: pick a profession to see every guild member who has it, with their skill (for guildmates who run Charter), recipe count, when they were last online, and the rare and epic items they can craft (from Profession Master). Search by name, profession or craft to find who can make an item. Click a member to open their card; right-click for whisper and the other options.
- First Aid, Fishing, Cooking and the gathering professions (Herbalism, Mining, Skinning) are no longer shown anywhere in Charter, including your own professions.
- Guild invites: WoW Forever only allows guild invites from the game's own guild window, so the new Invite button on the Roster tab (next to the search box) clicks the game's own Invite Member button for you and its invite box opens straight away. The first time in a session it opens the guild window instead (click Invite Member there once). "Invite to guild..." in the right-click menu asks first, then opens the game's invite box with the name filled in.
- Fixed: after using the game's guild window, the guild key (J) sometimes kept opening the game's window instead of Charter.
- New Overview tab, replacing the Guild tab: headline numbers (characters, players, online now, active this week, inactive, at max level, using Charter), members by rank, classes and levels as bar charts, the guild information (editable with permission), and for officers what happened in the last 7 days (joins, leaves, promotions, demotions, level milestones, returns). It also has the button to the game's own guild window.
- The message of the day on the Roster tab is bigger and wraps, so the whole message is readable. Officers edit it from there.
- The window can now be stretched sideways as well as up and down (drag the bottom-right corner). The chat and the Professions tab use the extra width.
- If the game blocks one of Charter's actions, Charter now says exactly what was blocked in chat, and `/charter probe` includes it.
- The Chat tab is gone: guild chat is already on the left of the Roster page.

## 0.3.2

- Fixed: pressing the guild key (J) opened the game's guild window (sometimes together with Charter) instead of Charter. Charter now takes over straight after the key, and closes the game's window again if it reopens a moment later (without closing Charter, so one press is enough).
- The "Open the game's guild window" button keeps that window open until you close it.
- With `/charter debug` on, pressing J prints what Charter did, to help track down problems.

## 0.3.1

- Fixed: with "Open Charter instead of the guild window" on, the guild key (J) opened the game's window. Charter now takes over whenever the game's guild window opens, however it was opened.
- The window opens at 900 × 600 (you can still drag the bottom-right corner to resize it).
- New Roster layout: guild chat and the message of the day fill the left side, and the guild list sits on the right. Click a member to open their card beside the window (click again, or the X, to close it). The list shows Name, Class (in class colours), Lvl and Rank, and you can sort by any of them. Online members are bright, offline ones dimmed, and members in the Looking For Group tool get a blue LFG tag; hover a name for their zone or when they were last seen.
- Join dates are no longer shown anywhere (roster, member card, tooltips, export).
- Simpler roster: the Joined and Alts columns are gone (alts are on the member card), giving names, ranks and zones more room. Alts are always grouped under their main (the Group alts button is gone); click the + at the left of a row to show them.
- Fixed: the roster could show no members after the guild action buttons were added. A problem in the chat strip or member card can no longer blank the list, and any error is printed in chat.
- Right-click any name in Charter (roster rows, the member card's name, and names in guild chat) for Whisper, Invite to group, Add friend, Ignore and Copy character name. Officers also get Create public note, Create officer note, Set main, and Promote, Demote and Remove (each asks to confirm). Left-click a name in chat to whisper.
- "Copy character name" also in the game's guild window right-click menu, with a small copy box that closes once you've copied.
- Invite, Promote, Demote and Remove now work. WoW Forever blocks addons from doing these directly, so Charter's buttons now run the game's own commands (/ginvite, /gpromote, /gdemote, /gremove) when you click them. They're unavailable in combat. Press Invite with the mouse; Enter only finishes typing the name.

## 0.3.0

- Guild chat under the roster (toggle with the Chat button), so you can chat while browsing members.
- Click a column header to sort by it; click again to reverse. Sorting by Zone / last seen puts players in LFG first, then online players.
- Officers now see the game's own officer notes on WoW Forever.
- The window header shows your full character name.
- The window opens taller by default to fit the chat.

## 0.2.0

- Guild tab: hovering a member in the game's guild window shows Charter's details (main or alts, join date, rank, profile, professions, LFG status and notes).
- Guild tab: right-click a member for Charter's notes and (officers) Set main.
- A Charter button on the game's guild window.
- Notes: guild notes (officers write them, everyone sees them) and private notes (only you), alongside officer notes.
- The game's public notes are shown on member cards, in tooltips, in search and as an optional roster column. Officers also see the game's officer notes.
- Professions and skill levels, shared by each player's own Charter, with a profession filter.
- Looking For Group: guildmates' listings shown in the roster, card and tooltip, from Charter users and from LFG searches you run. New "In LFG" filter.
- Alts are grouped under their main in the roster (click the Alts number to expand).
- Officers: an "Unlinked" filter, and alt suggestions read from public notes like "Alt of Kaelen", confirmed with one click.
- A player only counts as inactive if none of their characters has been online.
- The Guild Master sets which ranks count as officers, and everyone running Charter uses the same setting.
- The officer change log is shared between officers (last 30 days).
- The window remembers where you put it, and its height can be changed from the bottom-right corner.
- A one-time message when a guildmate is running a newer version of Charter.
- Chat tab: guild chat, and officer chat for officers, with the message of the day on top.
- Guild tab: message of the day and guild information (editable with permission), invite a player, members by rank, and a button to the game's own guild window.
- Promote, Demote and Remove (asks first) on the member card, for ranks allowed to use them.
- Option to open Charter instead of the game's guild window (guild key and guild button), plus a "Toggle Charter" key binding.
- `/charter guild` opens the game's own guild window.
- `/charter probe` also reports the guild window type, guild actions, and the profession and LFG functions available.

## 0.1.0

- First beta.
- One window (`/charter` or `/ch`): roster with search and filters, member cards, alts, join and rank history.
- Player profiles: Discord name, role and play times, set by the player.
- Characters you log in on the same account are offered as alts automatically.
- Officer-only change log: joins, rejoins, leaves, rank changes, level 60s, returns from inactivity and name changes.
- Officer notes kept in the addon and shared over the officer channel only.
- Sync between guildmates running Charter over the guild addon channel.
- `/charter probe` reports what guild data the Forever client gives addons.
