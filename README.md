# LootTally

Compact loot-vote counters for **WoW Forever**, displayed directly on Blizzard's Need, Greed, and Pass buttons.

Hover a count badge to see who selected that option. Names are colored by class, and your character is marked **(you)**.

## Features

- Readable count badges on the original loot prompts.
- Player-name tooltips without a larger window.
- Optional movement of the loot prompt stack, with saved position.
- Separate Transmog and Disenchant counts when those buttons are available.
- No external addon libraries or automatic voting.

Targets WoW Forever 1.60.1, interface **16001**. The counters have been viewed in game; hover and click-through behavior still need in-game verification.

## Installation

Copy the addon files into a folder named `LootTally` inside your client's `Interface/AddOns` directory. The structure must be:

```text
Interface/AddOns/LootTally/
  LootTally.toc
  Core.lua
  Overlay.lua
  LootTally.lua
  README.txt
```

Do not leave an extra version or repository folder between `AddOns` and `LootTally`.

Restart WoW for the first installation. Updates from 0.2.x to 0.3.0 only need `/reload` after replacing the files. Enable LootTally in the game's AddOns list.

## Commands

| Command | Action |
| --- | --- |
| `/loottally` | Show help |
| `/loottally unlock` | Show a draggable handle for the loot prompt stack |
| `/loottally lock` | Save the position and hide the handle |
| `/loottally reset` | Restore LootTally's initial mover position and unlock |
| `/loottally test` | Toggle a separate sample window outside live rolls |
| `/loottally status` | Show version, API selection, prompt count, and read errors |

You can also right-click the unlocked handle to lock it. The sample window does not create a real loot roll or test Blizzard's buttons.

## Counts and limitations

Zero means no reported votes for that choice. A dash means information is unavailable or the history match is ambiguous. Unanswered votes are never counted as Pass.

On Forever, history uses encounter/drop IDs rather than the prompts' roll IDs. LootTally matches full item links and available start times, accepting only unique matches in both directions. Simultaneous identical drops may show dashes rather than potentially incorrect counts. Classic-style history, when available, uses exact roll IDs.

- Designed for Blizzard's keyboard/mouse loot prompts. Custom replacement windows and the controller interface are not supported.
- An addon that hides Blizzard's loot prompts will also hide these counters.
- Counts disappear when Blizzard hides the corresponding prompt.
- Tooltips show up to 20 player names, followed by a remaining-player count.
- Names and votes are limited to what the client exposes.

## Development

| File | Purpose |
| --- | --- |
| `Core.lua` | Vote snapshots, record lifecycle, and history matching |
| `Overlay.lua` | Counter badges, tooltips, and prompt positioning |
| `LootTally.lua` | API readers, events, commands, and mover/preview |
| `tests/run.lua` | Standalone test harness with mocked WoW APIs |

Run the tests from the repository root with Lua 5.2 or newer:

```sh
lua tests/run.lua
```

The addon itself uses Lua 5.1-compatible syntax. Mock tests do not replace in-game testing of rendering, input, and server reporting.

Build an installable ZIP from PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\package.ps1
```

The archive is created in `dist/` with a single `LootTally/` folder. Development files are excluded. Generated archives are not committed to Git.
The execution-policy option applies only to this PowerShell process; it does not change your saved system policy.

## Reporting issues

Include `/loottally status` output, reproduction steps, and a screenshot while the affected loot prompt is visible. For Lua errors, enable `/console scriptErrors 1` and include the error text. Remove any personal information you do not want to share.

## License

A distribution license has not yet been selected. No MIT or other open-source license is currently granted by this repository. Choose and add a license before publishing the addon on CurseForge, and use the same license there and in the release archive.
