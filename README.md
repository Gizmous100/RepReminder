<p align="center"><img src=".github/logo.png" width="128" alt="Rep Reminder logo"></p>

# Rep Reminder

A World of Warcraft addon (WoW Forever). When you enter a dungeon, it reminds you to use the item that lets you gain reputation there, or to take off an Argent Dawn trinket that does nothing there. Outside too, it tells you to put that trinket on in the Plaguelands and to take it off anywhere else. After a boss dies, it reminds you to loot its Tarnished Undermine Real. You choose where: a window in the middle of the screen, a line in the chat, both, or nowhere. Click the item's icon in the window to use it. The window goes away once it is done.

Type `/reprem` in game, or click the minimap button.

## Install

**From CurseForge:** install it with the CurseForge app. Pick your *WoW Forever* installation first.

**From GitHub:**
1. Download the latest release zip (or *Code → Download ZIP*).
2. Put the folder into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Make sure the folder is named exactly **`RepReminder`**. *Download ZIP* names it `RepReminder-main`, so rename it.
4. Restart the game or type `/reload`.

## What it reminds you of

- **Elemental Attractor** (Horde) or **Arcane Censer** (Alliance), in every dungeon and raid: use it when its buff, Magical Awareness, is off. While it is up, casters and strong enemies drop Motes of Unstable Magic. The Horde turns them in for the Earthen Ring, the Alliance for the Kirin Tor.
- **Seal of the Dawn**, **Rune of the Dawn** or **Argent Dawn Commission**, in Stratholme, Scholomance and the Plaguelands (Eastern and Western): put it on when you don't wear any of them. The Scourge drop Scourgestones for the Argent Dawn only while you wear it. Kills there give Argent Dawn reputation without it.
- **The same trinkets, worn anywhere else:** take it off. Argent Dawn reputation comes only in Stratholme, Scholomance, Naxxramas and the Plaguelands, so in every other dungeon, raid and zone the trinket takes the place of a better one. Click its icon to put back the last trinket you wore that is in your bags: the addon remembers the trinkets you wear (the last 10, per character). With none of them in your bags, the click puts the Dawn trinket into your bags. Trinkets change only out of a fight.

You only get a reminder for an item you have: in your bags, or worn for the one to take off. Each one can be turned off in the settings.

No other WoW Forever item works like these (checked in December 2026). Items you only turn in, like Scourgestones or Blackmaw Pouches, drop without anything to use or wear.

### The Tarnished Undermine Real

In the dungeons from Sunken Temple on, each boss has a **Tarnished Undermine Real** for you once a day, in its corpse. You trade them in Booty Bay. As soon as such a boss dies, you are reminded to loot it, with the boss's name (in a fight, once it is over). The reminder goes once the Real comes, with the X, or 10 minutes after the kill. Nothing is said for a boss you looted today, or when you have the most Reals you may.

- The bosses are known by the fight's ID, which the game doesn't hide in dungeons. The list follows ForeverDungeonJournal: every boss of Sunken Temple, Blackrock Depths, Blackrock Spire, Dire Maul, Scholomance and Stratholme, but the ones it found give none (most of Blackrock Depths' first half, the guards of Dire Maul North...). Also Blackmaw Hold and Shaper's Terrace, where no loot table shows the Real yet.
- A boss with no fight ID (Pusillin, Ezra Grimm) gets no reminder.
- A Real that comes is counted for the last boss you killed.

## Settings

- **What to remind you of:** a check box for each item group, and one to take the Dawn trinket off elsewhere. Under each: the reputation, where it counts, and whether the item is in your bags or worn. Then one for the Real, with how many bosses gave you theirs today.
- **Where to remind you:** the middle of the screen and the chat, the middle of the screen only, the chat only, or nowhere (off).
- **Sound** with the reminder (the raid warning sound).
- **Minimap button.** Left-click: the settings. Right-click: reminders off, and again back on. Drag: move it round the map. It is also in the game's addon menu.
- **Test** shows a reminder now, as set. **Window to the middle** puts the reminder window back. You can drag it anywhere.

## How it works

- **Each time you enter** a dungeon or raid it checks. It tells you once for each item, not again while it waits.
- **Outside** only the Dawn trinket counts. It checks when you come out of a dungeon, and when you go into or out of the Plaguelands. Closed with the X, it stays closed until then. Not in battlegrounds.
- **The icon is a button.** Clicking it uses the item. A trinket goes on as with a right-click in your bags. To take a Dawn trinket off, it puts back the last trinket you wore, or the Dawn one into your bags. A Real's icon does nothing: you loot the boss.
- **The X closes the window** until you enter again. It also comes back after a death or when the buff runs out.
- **In a fight** the game does not let addons show or hide a window with a button. The window fades, and a new reminder waits until the fight is over.
- **In dungeons the game hides your buffs from addons.** So the addon keeps the buff's end time itself: read outside, set when you use the item, cleared when you die. If it doesn't know, it reminds you. One click too many is better than a run without the buff.

## Commands

- `/reprem`: the settings.
- `/reprem test`: what a reminder looks like now (again to hide the window).
- `/reprem both` | `screen` | `chat` | `none`: where reminders go.
- `/reprem sound`: the sound on or off.
- `/reprem status`: what the addon knows now.
- `/reprem minimap`: hide or show the minimap button.
- `/reprem reset`: the reminder window back in the middle of the screen.

## Tests

`luajit tests/test_repreminder.lua` runs the addon against a fake game API. GitHub runs it on every push.

## Releases

A tag such as `v1.2.0` builds the zip and publishes it as a GitHub release (`.github/workflows/release.yml`, with the BigWigs packager). The tag must match `## Version:` in `RepReminder.toc`, and `CHANGELOG.md` needs a `## 1.2.0` section. The zip also goes to CurseForge (project 1865488) as a WoW Forever file, when the repository has a `CF_API_TOKEN` secret.

*Actions → Release → Run workflow* only builds the zip, as a downloadable artifact, without publishing anything.

A release doesn't change the CurseForge project page. The page's description is kept in `.github/curseforge-description.html`, as HTML. When a release adds or renames a feature, update that file and paste it into **Description** in the CurseForge author console. The project's logo is `.github/logo.png`.
