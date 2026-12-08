LootTally 0.3.0
WoW Forever 1.60.1 / interface 16001

WHAT IT DOES
Shows large, outlined vote-count badges on the Need, Greed and Pass buttons of the
standard Blizzard keyboard/mouse loot prompts. The original buttons, item
art, tooltips, timer and click handlers remain in place. There is no separate
live loot window. Transmog and Disenchant get their own counters if present.
The counters disappear with Blizzard's prompts, including after your choice
if Blizzard closes that prompt. They are counts, not additional vote buttons.

INSTALL / UPDATE
Extract the ZIP into Interface\AddOns. The exact final path must be:
Interface\AddOns\loottally\LootTally.toc
Do not leave it nested inside a LootTally-0.3.0 folder.
Replace the existing addon files. Updating from 0.2.x only needs /reload.
For a first installation or update from 0.1.0, restart WoW once.

COMMANDS
/loottally           Show help
/loottally unlock    Show a draggable handle and move Blizzard's loot stack
/loottally lock      Save the position and hide the handle
/loottally reset     Restore LootTally's initial mover position and unlock
/loottally test      Toggle a separate sample of the counters outside live rolls
/loottally status    Print version, API, visible prompt count and read errors
Right-click the unlocked handle to lock it. Your position persists.
Prompts retain Blizzard's positioning until you first use unlock/reset.
Position changes wait until combat ends. Preview does not submit any rolls.
The sample window is only a development preview, not a Blizzard loot prompt;
live loot always uses Blizzard's actual prompts and takes priority.

MATCHING AND DASHES
Counts are rebuilt from snapshots, so duplicate events do not inflate them.
Unanswered votes are not Pass. Main/off-spec Need are combined under Need.
Classic history exposes roll IDs: those are matched directly.
Forever's modern history exposes encounter + drop IDs, with no direct API
mapping back to a prompt's roll ID. LootTally compares the full item link and
history start time (when available), and only accepts a unique match in both
directions. Queued rolls are included. A dash means not yet available,
ambiguous, or an API read failure; zero means an actual reported count of zero.
Simultaneous identical drops may show dashes instead of counts. This is an
intentional limitation rather than assigning votes to an arbitrary copy.
No external tools, client modifications, or automatic voting are used.

TESTING
29 automated checks cover counting, history adapters, unique/ambiguous
matching, errors, overlay labels, and mover commands using mocked WoW APIs.
The actual Forever frame layout and live server reporting still need an
in-game test. Test with Blizzard's default keyboard/mouse loot UI; custom
replacement loot windows and the controller-specific interface are not
supported. Another addon that hides Blizzard's prompts must be disabled
for these overlays to be visible.

1. Install, restart and run /loottally status.
2. In a dungeon, confirm readable badges appear on the original vote buttons.
3. Have players choose one at a time; compare counts with loot history.
4. Check multiple rolls, identical items, cancellation and reused prompts.
5. Unlock, drag, lock, then /reload to check the saved position.
6. Report any error using /console scriptErrors 1 and /loottally status.

DEVELOPMENT
Core.lua: vote counting, records and conservative prompt/history matching.
Overlay.lua: labels on Blizzard frames and optional stack positioning.
LootTally.lua: history readers, events, mover and sample preview.
Run tests from this directory: lua tests/run.lua (Lua 5.2+ for the harness).
The addon uses Lua 5.1-compatible syntax and has no runtime dependencies.

API references:
https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/LootHistoryDocumentation.lua
https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/GroupLootFrame.lua

BADGE TOOLTIPS (0.3.0)
Hover a number badge to see who selected that choice, sorted by name and
colored by class. Your character is marked (you). No additional window space
is used. The tooltip refreshes as votes change and hides with the prompt.
Zero votes show an empty message; ambiguous/unavailable matches show no names.
Tooltips list up to 20 names plus a remaining-player count for large groups.
Badge mouse clicks pass through to the original Blizzard button; the badge
is entirely inside that button. Hovering the icon keeps Blizzard's tooltip.
Please verify hover, voting and confirmation dialogs in game after updating.
