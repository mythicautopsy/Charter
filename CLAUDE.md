# Charter

Shared WoW Forever rules: ../CLAUDE.md (if present locally).

Guild manager for WoW Forever: roster, member cards, mains/alts, player
profiles, join and rank history, officer-only change log and officer notes,
synced between guildmates over the guild addon channel. Beta.

## Files
- `Charter.toc`, `Core.lua` (CharterDB, events, slash), `Util.lua` (names,
  time, text, secret values), `Roster.lua` (scan, diff, log, event-log
  backfill), `Comm.lua` (paced send queue, split/join), `Sync.lua` (shared
  fields, digest/push, permissions), `Probe.lua` (`/charter probe`),
  `UI.lua`, `UIRoster.lua`, `UILog.lua`, `UISettings.lua`.
- `Charter-summary.md` — design notes, Forever findings, open assumptions and
  a per-version change log. **Read it before touching roster, sync or name
  handling**, and add a `Changes` entry for every version.

## SavedVariables `CharterDB`
- `settings`: officerRankMax (1), inactiveDays (30), milestoneLevel (60),
  windowScale, syncEnabled, debug.
- `guilds[guildKey]`: members[guid], former[guid], log, baselined, lastScan.
- `myChars[guid]` (characters on this account), `accountMain[guildKey]`,
  `probe` (last `/charter probe` report).

## Behaviour to keep
- Never log a departure from one roster read: a read with any missing or
  secret row is skipped entirely, and a member must be missing from 2
  complete reads.
- Forever names are two-part ("First Surname"). Never split on "-"; only strip
  a trailing "-Realm" that matches the player's own realm.
- Officer notes only travel on the OFFICER addon channel.
- Manual join dates always beat automatic ones; between automatic dates the
  earlier wins; otherwise the newest edit wins.
- No libraries for now. Events (Raid-Helper import) are deferred.
- When something about Forever's API is uncertain, add it to
  `/charter probe` and ask me to test rather than guessing.

## Slash: `/charter`, `/ch` — opens the window; probe, scan, sync, debug,
reset, help.
