# Charter – design notes

Status: 0.1.0 beta (28 Nov 2026), 0.2.0 beta and 0.3.0 beta (29 Nov 2026)
released. 0.2.0 was probed in game (see below); the 0.2.0-beta tag sits on an
earlier commit, so 0.3.0 is the first release with the post-probe fixes.

## What it is
One window for the whole guild. Players get a roster, member cards, a profile
(Discord name, role, play times) and main/alt links. Officers additionally get
a change log, officer notes, join-date correction and exports. Inspired by
Guild Roster Manager's officer tools but written from scratch (no GRM code;
GRM's licence forbids derivatives).

Proposal doc and UI mockups live in claude.ai (Proposal: A modern guild roster
manager for WoW Forever; Roster Forge — UI proof of concept).

## Decisions
- Forever only (interface 16001).
- One window; the Log tab and officer buttons appear by guild rank.
- Change log: officers only.
- No libraries for the first release; sync code lives in Comm.lua/Sync.lua.
  Split into a shared library only when a second addon (likely PlayerNotes)
  needs it. LibDeflate only if compression is ever needed.
- Events with Raid-Helper import: deferred to a later update. Plan: an
  officer pastes an import string (from Raid-Helper's JSON or a TMB Bot
  command) and Charter shares it over the guild channel.

## Confirmed in game (probe, 29 Nov 2026, 0.2.0)
- Interface 16001, project 18. issecretvalue exists.
- Guild key has no realm. Roster gives all members (301), offline included,
  with GUIDs and two-part names, no realm suffix.
- Guild event log exists (100 entries) with invites, joins and promotions,
  actor in p1, target in p2.
- C_GuildInfo.IsGuildOfficer works; CanViewOfficerNote and
  CanEditOfficerNote do NOT exist (fall back to IsGuildOfficer).
- UnitName("player") returns only the first name ("Cassie"); use the
  roster record for the full name.
- Guild window is the modern CommunitiesFrame; Menu.ModifyMenu exists; both
  hooks attach. No classic GuildFrame.
- Invite, promote, demote, remove, set MOTD and set guild info functions all
  exist and report permission for an Officer. BUT invite is blocked when an
  addon calls it ("blocked by Blizzard", reported 30 Nov 2026); promote,
  demote and remove assumed the same. 0.3.1 runs them through secure
  macro buttons (/ginvite, /gpromote, /gdemote, /gremove) parented to
  UIParent and laid over Charter's buttons, hidden in combat.
  MOTD and guild info setting are still direct calls; untested in game.
- GetProfessions/GetProfessionInfo work; GetSkillLineInfo does not exist.
- C_LFGList with GetActiveEntryInfo, GetSearchResults, GetSearchResultInfo,
  GetActivityInfoTable and Search exists.
- Addon messages to GUILD send (result 0).

## Forever facts relied on
- Modern Mainline API (12.1.5 family) with Midnight-style "secret values" in
  restricted states.
- Addons can't write officer notes or guild info text, so Charter keeps its
  own data and syncs it.
- Addon messages are blocked inside instances; the send queue pauses there.
- Two-part character names, unique per region and ruleset, no realm.
- No guild calendar, guild bank or guild finder.

## Open assumptions (check with /charter probe)
1. `GetGuildRosterInfo` returns GUIDs and all members, offline included,
   without changing the "show offline" option.
2. Names from the roster and from `CHAT_MSG_ADDON` senders use the same
   format, so senders can be matched to roster entries.
3. The guild event log (`QueryGuildEventLog`, `GetGuildEventInfo`) exists and
   gives invites, joins, promotions, demotions and removals.
4. `C_GuildInfo.IsGuildOfficer` or `CanViewOfficerNote` identifies officers.
5. Addon messages to GUILD and OFFICER work in the open world.

6. Which guild window Forever uses: the modern Guild & Communities window
   (CommunitiesFrame, member list ScrollBox, GetMemberInfo) or the classic
   Guild tab (GuildFrameButtonN with .guildIndex). Both are hooked.
7. Menu.ModifyMenu tags for guild members: MENU_UNIT_COMMUNITIES_GUILD_MEMBER,
   MENU_UNIT_GUILD, MENU_UNIT_GUILD_OFFLINE. Unverified on Forever.
8. Professions: GetProfessions/GetProfessionInfo, else GetSkillLineInfo with
   English profession names.
9. LFG: C_LFGList.GetActiveEntryInfo for our own listing; search results give
   only the leader's name, so only guildmates leading a listing are noticed.

## Guild tab integration
- Tooltip lines are added after the game's own (HookScript OnEnter), never
  replacing anything. Classic rows get a tooltip from Charter.
- Right-click entries via Menu.ModifyMenu; no taint-prone dropdown code.

## Replacing the game's guild window
- Optional (settings.replaceGuild, off by default). Post-hook on
  ToggleGuildFrame: after the game opens its window, Charter closes it with
  HideUIPanel and opens itself; pressing the key again closes Charter.
  Skipped in combat to avoid blocked-action errors. OpenGameGuildWindow sets
  allowGameGuild to bypass. Watch for taint reports from HideUIPanel.
- Guild actions use C_GuildInfo.* if present, else the classic globals
  (GuildInvite, GuildPromote, GuildDemote, GuildUninvite, GuildSetMOTD,
  SetGuildInfoText). Remove may need a hardware event; it runs from a
  confirmation popup click. Guild info editing may be blocked on Forever
  like notes; Charter checks and says so.
- Chat tab keeps this session's guild/officer messages only (not saved).
- Left in the game's window: rank names and permissions, communities.

## Notes
- onote (officers, OFFICER channel), gnote (officers write, GUILD channel),
  private notes in CharterDB.privateNotes (never sent).
- The game's public note (rec.pnote) and officer note (rec.gameONote, only
  when CanViewOfficerNote) are read-only copies refreshed on each scan.

## Alts
- Links: players via "Make my main" (account-wide), officers via Set main.
- Suggestions: an unlinked character whose public note contains "alt" and a
  guildmate's full name (or a unique first name) gets a suggested main;
  officers confirm. Never automatic.
- Player-level activity: PlayerLastOnline = newest of main + alts.

## Sync design
- Shared fields per member: joined (j), main (m), discord (d), role (r),
  plays (z), gnote (g), prof (p), lfg (l) on GUILD; onote (o) on OFFICER.
  Guild settings record ("guild"): officerRanks (k), Guild Master only.
  Each stored as { v, t, by }.
- Officer log: scope "log" on OFFICER; digest = hash of entry ids (kind |
  guid | text) from the last 30 days; push sends up to 150 entries. Merge
  keeps one entry per id within 3 days, earliest time wins.
- On login (15 s after the first roster read) a client sends a digest per
  scope. Anyone whose digest differs answers with theirs, and both push
  their records after a random 2–8 s wait (skipped if someone pushed in the
  last 12 s). Records merge field by field, so pushes are safe to repeat.
- Incoming edits are accepted only if the editor may make them: officers
  for joined and onote; the character itself or officers for main; the
  character, its alts or officers for profile fields. Officer status of
  others comes from their rank vs `officerRankMax`.
- Send queue: burst 4, then one message per 1.2 s; messages over 240 bytes
  are split (F/M/L parts).

## Join dates
- 30 Nov 2026: the author doesn't need join dates, so they are hidden
  everywhere (roster, card, tooltips, export). The data is still collected
  and synced (field "joined", JoinInfo/JoinText) in case it's wanted later.
- The game's guild event log holds only the last 100 events; in The Monsoon
  Brigade (301 members) that is about two days. No API gives older join
  dates, so first-scan members show "Before <first scan>" (g.baselineAt,
  else the earliest firstSeen). Forever launched 4 Nov 2026, so the real
  date lies between. The guild has no other record of join dates.

## Planned (after 0.3.0)
- Discord names for everyone (0.4.0). Server nicknames don't match character
  names, so links come from players: TMB Bot `/link <character>` command,
  plus automatic links from guild applications (they already carry the
  character name and the Discord account). An officer runs an export
  command in Discord and pastes it into Charter (Guild tab, "Import Discord
  list"); Charter fills the discord field for matched characters and syncs
  it. A player's own profile entry wins over the import. Accepted
  applications also carry a date, so the same import can set join dates for
  members who joined through the form.
- From the proposal: ban list with alts, promotion/inactivity rules with a
  macro, recruitment tracking, recipes ("Crafters" tab), Raid-Helper events (done in 0.3.11).

## Raid calendar (0.3.11)
- Events.lua: ParseRaidHelper reads flat JSON objects with patterns (sign-up
  objects have "userId" or "slotNumber"). Comp tool export (sample 25 Dec
  2026, Team A/B): slots[] {name, className = role (Tank/Healer/Melee/Ranged),
  specName (may end in a digit: "Holy1"), color = class colour, groupNumber},
  groups[] {name, position}, dividers[] {name, position} -> a group's team is
  the last divider before its position. No date in the comp export, so the
  officer types date and time (local) on import. Top-level fields (id, title,
  startTime) are read with every [...] removed; comp title "Composition Tool"
  is ignored. Event JSON (signUps, startTime, className Bench/Tentative/Late/
  Absence) is supported but untested against a real export.
- Name matching (ResolveSignup): officer link (g.rhLinks[userId] = guid),
  then <...>, (...), bare, [...] as full names, then a unique first name (or
  unique with the same class). "(...)" becomes a note unless it was the name.
- Sync: scope "ev" on GUILD, kinds E (full raid), X (removed), Q (ask). Only
  E/X from officers are accepted; officers answer Q 2-6 s later, skipping a
  raid sent in the last 30 s. eventsGone stops a stale copy coming back.
- Editing (officers): ev.groups {[n] = team} is kept so empty groups stay
  drop targets (8 blank groups for a raid made from a sign-up list); sent
  as h[9] "1:Team A;2:..". MoveSlot: grp (cap 5), st (Bench/Tentative/Late/
  Absent), unplace, swap. MergeRaid matches by Discord userId (else name):
  a comp sets groups (and unplaces anyone missing from it), a sign-up list
  only adds people and updates status of the unplaced. EventChanged sends
  the whole raid 3 s after the last change.
- Raid roles: slot.tag ("RL,MT,OT" list; RL and MT unique per team),
  slot.heals = tank's SlotKey (Discord id, else "n:"..name) or "raid";
  wire fields 11-12. Auto-tag from " RL "/" MT "/" OT " in name or note.
- Discord ids: FIELDS.did (code "u", pub, rule profile) on the player's
  main. ResolveSignup order: rhLinks -> did (the named character if it's
  theirs, else the main) -> slot.c -> full names -> unique first name
  ("guess"). SaveEvent saves did for "name"/"link" matches only, never
  guesses; RememberDiscord moves an id off a previous holder. Old clients
  ignore code "u" (their pub hash differs, which only means extra pushes).
- Invite/sort: RaidWanted maps a team's groups to 1..n; InviteRaid fills
  the party, converts to raid on GROUP_ROSTER_UPDATE, then invites the rest
  (0.15 s apart); SortRaid makes up to 6 SetRaidSubgroup/SwapRaidSubgroup
  moves per pass, 0.7 s apart, up to 15 passes. All pcall'd; untested on
  Forever (probe line "Raid tools").
- JSON reader: check for an empty value before the general string pattern
  (the lazy pattern ran into the next field).
- Cohort (separate raid addon) is being folded into Charter later; its group
  optimiser / attendance ideas would build on this data.

## Changes
### 0.3.11 (released 25 Dec 2026 with 0.3.10's changes)
- Calendar tab (UICalendar.lua) and Events.lua; see "Raid calendar".
  Tab order: roster, professions, calendar, overview, log, settings.

### 0.3.10 (released as part of 0.3.11)
- Roster: state.online -> state.offline ("Show offline" chip); charPasses
  requires online unless offline or inactive is on. Profession cycler
  removed (state.prof gone); headers at -64, rows at -84.
- Overview: "The last 7 days" (officer log counts) removed; nothing in its
  place for now (a profession-coverage and then a cooldowns section were
  tried and dropped: the Professions tab already covers both).

### 0.3.9 (released)
- Card: btnWhisper (primary) at the start of the player row, shown for
  anyone not on your account; btnMain takes that spot on your own
  characters; Edit profile / My note shift right. Whisper goes to the
  online alt (PlayerOnlineChar) when the member is offline.
- Chat history: C.chatLog is CharterDB.chat[guildKey] once READY (kept 3
  days / 300; timestamps now GetServerTime). chatSeen[guildKey] = last
  online (60 s ticker + PLAYER_LOGOUT). On login, if away > 2 min, send
  "H" (scope chat / ochat) with since = max(lastSeen, now - 24 h); peers
  wait 1-5 s, cancel if another "Y" for that requester is seen, else reply
  "Y" with up to 60 messages (t, sender, text). Merged with dedupe (same
  sender/channel/text within 5 s), marked away, shown under a "while you
  were away" divider. C.ShortGuid / C.LongGuid exported from Sync.lua.
- Blocked-action notice is debug-only now (user asked to hide it). Open:
  ADDON_ACTION_BLOCKED UNKNOWN() x3 in combat when a guildie logs off -
  suspected taint via the Communities member-list hooks (GuildHooks.lua);
  waiting for a taint.log (/console taintLog 1) to confirm.

### 0.3.8 (released)
- Resize jitter (reported on a 2160p screen): the window was anchored at
  CENTER, so StartSizing("BOTTOMRIGHT") grew it both ways and the corner
  outran the cursor. The grip now re-anchors TOPLEFT (GetLeft/GetTop vs
  UIParent BOTTOMLEFT) before StartSizing; win.sizing skips the 0.05 s
  RefreshWindow during the drag and refreshes once on mouse up (or hide).
- Window strata HIGH -> MEDIUM (user asked) with SetToplevel(true); the
  card and the secure overlays follow it (overlays copy the placeholder's
  strata), dialogs stay DIALOG.
- Item links into Charter's chat input: hooksecurefunc on ChatEdit_InsertLink
  and ChatFrameUtil.InsertLink inserts into a C.chatInputs box that has focus
  (or lost it < 0.5 s ago); same link within 0.2 s ignored (double hook).

### 0.3.7 (released 10 Dec 2026, full release)
- Roster: LIST_W 320 -> 430 with a "zone" column (x 324, w 104): zone of
  the online character (zoneOf: rec or PlayerOnlineChar for grouped mains),
  else last seen (muted). SORTS.zone: online by zone name, then seen.
- PM cooldowns: PM_Data[node].cooldowns[name-realm][spellId] = ready-at
  (0 = ready). readCooldowns -> g.pmCooldowns[guid][key], C.COOLDOWNS:
  transmute (Arcanite/Legionite/elementals share a timer: max), mooncloth
  18560, salt 19566 (Salt Shaker item). Iron to Gold / Mithril to
  Truesilver (1 h on Forever) skipped. C:Cooldowns(rec), C.CooldownText.
- Professions tab: "Cooldowns" entry (COOLDOWN_VIEW) under the profession
  list; rows show the soonest cooldown; recipe panel shows a Cooldowns
  group first (all in that view, else the profession's own).

### 0.3.6 (released 6 Dec 2026, full release)
- Chat links: OnHyperlinkClick now passes non-Charter links to SetItemRef
  (item card, shift/ctrl-click); OnHyperlinkEnter shows GameTooltip for
  item/spell/enchant/quest/achievement/talent/currency links. C.LinkifyURLs
  turns http(s)://, www. and discord.gg/ words (no "|" in them) into
  addon:Charter:url: links that open CopyName.

### 0.3.5 (released 6 Dec 2026, full release)
- 6 Dec: the CurseForge app auto-installed the 0.3.4 full release over the
  dev copy at 15:33; later single-file syncs left old Professions.lua in
  place, so the recipe panel saw old-format data (rare only, p.rare). After
  any release, sync the WHOLE folder and compare every md5.
- PM import keeps every craft (p.crafts, best first; pm.craftsBy), quality
  from itemColor: 1 common, 2 uncommon, 3 rare, 4 epic, 5 legendary, 6
  enchant (ff71d5ff, no item). Old rare-only data (p.rare / rareBy) still
  read until the next login scan.
- Professions tab: FILTERS chips (Common, Uncommon, Rare, Epic incl.
  legendary, Enchants) saved in settings.craftFilters (default rare+epic;
  none on = all). Members with PM data but no craft of the chosen quality
  are hidden and counted in the summary line. Tooltip capped at 40 crafts.
- Rows (after an icon-grid try the user disliked): compact table, LINE_H
  26, columns Skill / Recipes / Crafts (counts per quality, coloured) /
  Seen, zebra stripes; click toggles state.open[guid:prof], showing up to
  36 crafts in 210px columns (hover = SetHyperlink of the item or enchant
  link, shift-click = InsertLink). pmCrafts also keeps .s (recipe link) and
  .i (icon).
- User didn't like the expanding table either (nor recipes on the member
  card, reverted). UIProfessions rewritten as three panes: professions |
  members (MEMBERS_W 290, one line each, selected = gold bar) | recipe
  panel for the selected member (all crafts grouped by quality, hover
  tooltip, shift-click link). First member auto-selected.

### 0.3.4 (released 6 Dec 2026, full release)
- First try (hide CommunitiesFrame in combat) was blocked: "Interface
  action failed because of an AddOn" / ADDON_ACTION_BLOCKED UNKNOWN() - the
  guild window is protected in combat. Reverted.
- Now: C:ApplyGuildKey sets override bindings (SetOverrideBinding on a
  Charter frame) from every key of TOGGLEGUILDTAB to CHARTER_TOGGLE while
  replaceGuild is on; out of combat only (retried on PLAYER_REGEN_ENABLED);
  redone on UPDATE_BINDINGS (ignoring our own change for 0.5 s) and when
  the setting changes. The window hooks remain for the guild micro button
  (which still opens the game window in combat). Probe: "guild key=".

### 0.3.3 (released 6 Dec 2026 as a full release, tag 0.3.3; an earlier
0.3.3-beta tag on 3 Dec released the professions part only)
- Profession Master import (Professions.lua): reads PM_Data at login (3 s
  after READY) and on /charter scan into g.pmProf[guid] = {profs, updated},
  g.pmScanned. Node = the PM_Data entry holding our own roster name; the
  "-Realm" suffix is taken from our own key (PM uses "-USPvE"). Recipe counts
  from guildmates/own lists, levels only from ownLevels (our characters).
  Charter's own "prof" field wins; PM fills members without it (fromPM).
  Read only and pcall-guarded: PM_Data isn't PM's public API
  (ProfessionMasterApi only covers the logged-in character). Probe line
  "Profession Master:" reports loaded/api/realm/node/suffix/imported.
- Rare crafts: PM_Skills[skillId] (itemColor / |cnIQn link) gives quality;
  q >= 3 kept per profession as p.rare (skill ids, best first) and shared in
  g.pmCrafts[skillId] = {n, q, l}. C:PMCraft(id).
- Professions tab (UIProfessions.lua): profession list with counts on the
  left, variable-height member rows (skill, recipes, online/seen, up to 12
  rare crafts, rest in the row tooltip) on the right; search covers names,
  professions and crafts across all professions. Click = OpenMember,
  right-click = ShowNameMenu.
- First Aid, Fishing, Cooking, Herbalism, Mining and Skinning hidden
  everywhere (C.IGNORED_PROFESSIONS);
  still recorded in the shared "prof" field.
- Chat tab removed from TABS (UIChat's panel is still used on Roster; its
  page registration is unused). Tab buttons now size to their labels.
- Guild tab removed; UIGuild.lua became UIOverview.lua (key "overview"):
  stat tiles, barList for ranks / classes / level bands, guild info with
  Edit, officers' last-7-days counts from g.log, game window button. MOTD
  lives on the Roster tab (MOTD_H 96, wraps, Edit at top right). Roster
  search shrinks to make room for an Invite button (InviteToGuild).
- Window width is resizable now (900 to 1600, saved.w); Roster chat and
  Professions rows stretch, the Roster list stays 320 wide on the right.
- Open check: GetNormalizedRealmName on Forever vs PM's "USPvE".
- Guild invite reported blocked on Forever even through the /ginvite secure
  macro (Dec 2026). Added ADDON_ACTION_BLOCKED/FORBIDDEN capture
  (db.lastBlocked, printed, in the probe's guild actions line) and debug
  output of the macro run. Result: "A macro script has been blocked from an
  action only available to the Blizzard UI" - guild invite is Blizzard-UI
  only, macros included. User didn't want the chat-box route (press Enter),
  so C:InviteToGuild hides Charter, opens the game's guild window
  (OpenGameGuildWindow) and, given a name, shows CopyName. Charter must not
  open the game's invite popup itself: the popup state would be tainted and
  its Accept refused.
- Invite v3: C:InviteOverlay(placeholder, getName) - a SecureActionButton
  (type "click", attributes chosen in PreClick out of combat): clickbutton =
  CommunitiesFrame.InviteButton when Blizzard_Communities is loaded and the
  guild is the selected club ("popup"), else GuildMicroButton ("window",
  allowGameGuild set first), else the insecure InviteToGuild fallback.
  Popup name prefill: StaticPopupN with which == "ADD_GUILDMEMBER", edit box
  SetText (untested whether Accept still works after that). Right-click
  menu uses C:ConfirmInvite (dialog with an InviteOverlay button). Probe
  guild actions line: "invite via: ...".
- allowGameGuild now also expires: cleared in replacing() when the game
  window isn't open, and in the ToggleGuildFrame hook when it was set more
  than 1 s ago (a later J press is the user's). Promote/demote/remove still use secure macro buttons, probably
  blocked the same way (untested).

### 0.3.2 (released 30 Nov 2026; a typo tag 0.3.20beta also uploaded an
in-between build to CurseForge)
- Guild-key takeover rewritten: a ToggleGuildFrame post-hook takes over
  directly (whatever window opened); the window OnShow hook is the fallback
  and only acts on the guild view. Only the key hook toggles Charter (every press; a 0.75 s debounce there swallowed quick presses); the window hook only closes the game window and opens Charter if it's closed and no takeover in the last 0.75 s, since the game can reshow its window later and that used to close Charter (needing a second press); the game
  window is re-closed now / next frame / 0.2 s / 0.5 s, with Hide() if
  HideUIPanel doesn't close it. allowGameGuild now lasts until the game
  window hides. HookGuildReplace must still act on a window that is already
  showing when first hooked (Blizzard_Communities loads on first open, and the
  ToggleGuildFrame post-hook doesn't seem to fire for J on Forever). Debug lines show each step and which check stopped a takeover. In combat
  the game's window is left alone.
- Lesson: 0.3.2's first build called an undefined local (isGuildView) and
  threw on every J press. Check that every local helper is defined above its
  first use before shipping.

### 0.3.1
- Join dates hidden everywhere; Role replaces Joined on the card.
- Guild actions through secure overlay buttons (invite was blocked).
- "Before <first scan>" join dates for members who predate Charter.

### 0.3.0
- Fixes after the first in-game probe: game officer notes read via the
  officer check (CanViewOfficerNote is missing on Forever); header shows
  the full two-part name instead of UnitName's first name.
- Guild chat strip under the roster; reversible column sorting (LFG first
  when sorting by last seen); taller default window.

### 0.2.0
- Guild tab tooltip, right-click menu and button; guild and private notes;
  public and game officer notes shown; professions; LFG status; grouped
  alts; Unlinked filter and public-note alt suggestions; player-level
  activity; GM-set officer ranks; officer log sync; saved window position
  and height; newer-version notice; more probe checks; Chat tab; Guild tab
  (MOTD, guild info, invite, ranks); promote/demote/remove; open Charter
  instead of the game's guild window; key binding.

### 0.1.0
- First version: roster, member card, profiles, account main/alt linking,
  officer log, officer notes, join dates, exports, sync, probe.
