# Charter

Shared WoW Forever rules: ../CLAUDE.md (if present locally).

Guild manager for WoW Forever: roster, member cards, mains/alts, player
profiles, join and rank history, officer-only change log and officer notes,
synced between guildmates over the guild addon channel. Beta.

## Files
- `Charter.toc`, `Core.lua` (CharterDB, events, slash), `Util.lua` (names,
  time, text, secret values), `Roster.lua` (scan, diff, log, event-log
  backfill), `Comm.lua` (paced send queue, split/join), `Sync.lua` (shared
  fields, digest/push, permissions, officer log sync), `Professions.lua` (own professions, Profession Master import), `Events.lua` (Raid-Helper import, raid sync),
  `LFG.lua`, `Probe.lua` (`/charter probe`), `UI.lua`, `UIRoster.lua`
  (roster, member card, prompts), `UILog.lua`, `UISettings.lua`,
  `GuildHooks.lua` (game guild window tooltip, right-click menu, button),
  `GuildActions.lua` (invite/promote/demote/remove, MOTD, guild info,
  replacing the game's guild window, key binding), `UIChat.lua`,
  `UIOverview.lua` (Overview tab: stats, ranks, classes, levels, guild info), `UIProfessions.lua` (Professions tab), `UICalendar.lua` (Raid Calendar tab, import dialog), `Bindings.xml`.
- `Charter-summary.md` — design notes, Forever findings, open assumptions and
  a per-version change log. **Read it before touching roster, sync or name
  handling**, and add a `Changes` entry for every version.

## SavedVariables `CharterDB`
- `settings`: officerRankMax (1), inactiveDays (30), milestoneLevel (60),
  windowScale, syncEnabled, replaceGuild (false), debug. (rosterChat is
  unused since the 0.3.1 layout: chat always fills the Roster page's left side.)
- `guilds[guildKey]`: members[guid], former[guid], log, baselined, lastScan,
  guildRec (shared guild settings, e.g. officerRanks), events, eventsGone,
  rhLinks (Raid-Helper user id -> member guid, this client only). Shared
  field `did` = a player's Discord user id (on their main).
- `privateNotes[guid]` (never shared), `window` (position, height).
- `myChars[guid]` (characters on this account), `accountMain[guildKey]`,
  `probe` (last `/charter probe` report).

## Behaviour to keep
- Never log a departure from one roster read: a read with any missing or
  secret row is skipped entirely, and a member must be missing from 2
  complete reads.
- Forever names are two-part ("First Surname"). Never split on "-"; only strip
  a trailing "-Realm" that matches the player's own realm.
- Officer notes and the change log only travel on the OFFICER addon channel.
  Private notes are never sent.
- Alt links from public notes are suggestions only; an officer confirms.
- Guild invite is Blizzard-UI only on Forever (even secure macros are
  refused): C:InviteOverlay secure-clicks the game's own Invite Member
  button (or GuildMicroButton first). Never open the game's invite popup or
  call ToggleGuildFrame for it from Charter's own code.
- Promote/demote/remove are protected on Forever: never call the API
  directly; use C:SecureOverlay + C:SetSecureTarget (secure macro buttons on
  UIParent, positioned by screen coordinates and never anchored to Charter's
  frames, hidden in combat; C:SyncOverlays after moves).
- The guild key goes to Charter through override bindings (C:ApplyGuildKey);
  never Hide/HideUIPanel the game's guild window in combat (it's protected).
- Page builds and refreshes run in pcall and report through C:ReportError,
  so one broken part can't blank a tab.
- Manual join dates always beat automatic ones; between automatic dates the
  earlier wins; otherwise the newest edit wins.
- No libraries for now.
- Raids (Raid-Helper import) are only accepted from officers; one officer
  pastes, Charter syncs. Raid times are stored as epoch, shown in local time.
- When something about Forever's API is uncertain, add it to
  `/charter probe` and ask me to test rather than guessing.

## Slash: `/charter`, `/ch` — opens the window; probe, scan, sync, guild,
debug, reset, help. Key binding: CHARTER_TOGGLE.
