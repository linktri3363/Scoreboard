> [!CAUTION]
> # 🛑 DO NOT CONTACT ME IN GAME ABOUT THIRD-PARTY CONTENT OR ADD-ONS 🛑
> **This means no tells, no party chat, no linkshell chat. Do not bring it up in game at all.**

# Scoreboard

A Windower 4 addon for Final Fantasy XI that shows your alliance's DPS and damage in real time.

**Version:** 1.16 · **Author:** Suji. This copy is maintained by Linktri.

> Scoreboard is also built into [EnemyBar2](https://github.com/linktri3363/EnemyBar2) (`//eb sb`). If you use EnemyBar2, you don't need both.

## Features

- Live DPS, total damage and percent of damage for each player in your party and alliance
- Works even with chat filters on
- Can count only the monsters you choose
- Reports damage to the chat channel you pick

It reads your whole alliance's damage whether or not you're engaged, so support jobs in the back line still see everyone's numbers. The DPS clock runs whenever anyone in your alliance (or their pet) is engaged.

## Installation

1. Put the files in `Windower/addons/scoreboard/`.
2. In game: `//lua load scoreboard`
3. To load it every time, add `lua load scoreboard` to `Windower/scripts/init.txt`.

## Commands

`//sb` and `//scoreboard` both work.

| Command | What it does |
|---|---|
| `help` | Show the help text |
| `pos <x> <y>` | Move the scoreboard (you can also drag it) |
| `reset` | Clear all the data so far |
| `visible` | Show or hide the scoreboard. It keeps counting while hidden |
| `report [<target>]` | Report the damage |
| `reportstat <stat> [<player>] [<target>]` (or `rs`) | Report one stat |
| `stat <stat> [<player>]` | Show one stat to yourself. Follows your filters |
| `filter show` | Show the current monster filters |
| `filter add <mob1> <mob2> ...` | Count only these monsters. Part of a name or a Lua pattern works |
| `filter clear` | Clear the filters |
| `save [<filename>]` | Write the current parse to `data/parses/`. With no name, it uses the date and time. Never overwrites a file |
| `set <flag> <value>` | Change a setting and save it (see below) |

### Reporting

With no target, a report goes to your current chat mode. Targets are `s` (say), `p` (party), `l` (linkshell) and `t <player>` (tell).

```
//sb report                 Your current chat mode
//sb report l               Linkshell
//sb report t suji          Tell to Suji
//sb rs acc                 Accuracy, to your current chat mode
//sb rs crit p              Crit rate, to party
//sb rs acc tulia t suji    Tulia's accuracy, as a tell to Suji
//sb stat crit Flippant     Show only Flippant's crit rate
```

### Stats

`mavg` `mrange` `acc` `ravg` `rrange` `racc` `critavg` `critrange` `crit` `rcritavg` `rcritrange` `rcrit` `wsavg` `wsacc`

### Settings for `//sb set`

- `NumPlayers` (1-64), `BGTransparency` (0-255), `Font`, `SBColor`
- True or false: `CombinePets`, `ShowAlliDPS`, `ResetFilters`, `ShowFellow`, `OnePerLine`, `CompactSC`, `CreditPetDamageToOwner`

If `CombinePets` and `CreditPetDamageToOwner` are both true, pet damage goes to the owner.

`data/settings.xml` has the same options, plus:

| Setting | What it is |
|---|---|
| `display/pos/x`, `display/pos/y` | Position |
| `display/text/font` | Fixedsys, Lucida Console, Courier, Courier New, MS Mincho, Consolas or Dejavu Sans Mono |
| `display/text/size` | Font size |
| `UpdateFrequency` | Seconds between refreshes (default 0.5) |

## Good to know

- DPS is an estimate. The clock starts when anyone in the alliance engages, so if you engage late, your own DPS reads a little low.
- Numbers can differ from KParser's. Each one counts some damage the other misses.

## Credits

Written by Suji, with thanks to Flippant for feedback and to Zumi for the encouragement.
