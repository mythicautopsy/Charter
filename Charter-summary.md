# Charter – design notes

Status: written 28 Nov 2026, **never loaded in game yet**. First step is
`/charter probe` on the Forever client.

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

## Sync design
- Shared fields per member: joined (j), main (m), discord (d), role (r),
  plays (z) on GUILD; onote (o) on OFFICER. Each stored as { v, t, by }.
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

## Changes
### 0.1.0
- First version: roster, member card, profiles, account main/alt linking,
  officer log, officer notes, join dates, exports, sync, probe.
