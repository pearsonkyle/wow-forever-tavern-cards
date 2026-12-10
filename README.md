# Tavern Cards

[![CI](https://github.com/pearsonkyle/wow-forever-tavern-cards/actions/workflows/ci.yml/badge.svg)](https://github.com/pearsonkyle/wow-forever-tavern-cards/actions/workflows/ci.yml)

A card game inside **WoW: Forever**. Quest, raid and explore to earn cards, build decks, and play the house or
your friends without leaving the game.

**[Get it on CurseForge](https://www.curseforge.com/wow/addons/tavern-cards-tcg-hearthstone-simulator)** or from
[Releases](../../releases).

![The tavern table](docs/screenshots/match.jpg)

> **Beta.** Found a bug? Open an [issue](../../issues).

## Install

1. Download `TavernCards-<version>.zip` from [CurseForge](https://www.curseforge.com/wow/addons/tavern-cards-tcg-hearthstone-simulator) or [Releases](../../releases).
2. Unzip it into `World of Warcraft/_forever_/Interface/AddOns/`, so you have `AddOns/TavernCards`.
3. Restart the game. Open the card book with `/tc` or the minimap button.

## How it works

- **Earn cards** from quests, first boss kills, achievements and level milestones. Harder deeds pay rarer
  cards; raid bosses pay legendaries.
- **Already played a lot?** Past quests, achievements and boss kills pay out on your first login.
- **Find a card**: hover one you're missing to see which quest, boss, achievement or level pays it, with the
  zone and quest giver. Right-click → **Where to find** lists them all; search a zone or dungeon name.
- **Build decks** of 30 cards: one class plus Neutral. Craft missing cards with dust.
- **Play** the house at four difficulties, or **duel a friend** (`/tc duel Name`).
- **Share** decks as a chat link or code. Importing one shows what you own and where to earn the rest.
- **Hero classes**: Demon Hunter unlocks at level 20, Death Knight at 40, on any character.

Settings and commands: **Options → AddOns → Tavern Cards**, or `/tc help`.

## A closer look

<table>
<tr>
<td width="38%">
<h3>The card book</h3>
Every card you earn, in a two-page binder. Filter by class, type, rarity and cost, or search. Hover a card
for its full text.
</td>
<td><img src="docs/screenshots/collection.jpg" alt="The card book"></td>
</tr>
<tr>
<td><img src="docs/screenshots/deck-builder.jpg" alt="Building a deck"></td>
<td width="38%">
<h3>Build decks</h3>
Click cards to add them. The right page shows your list and mana curve; Auto-fill finishes a deck.
</td>
</tr>
<tr>
<td width="38%">
<h3>Card backs</h3>
Earned as you adventure: a dungeon's painting, a zone's map, your class or faction crest. The gallery shows
how to earn the rest.
</td>
<td><img src="docs/screenshots/card-backs.jpg" alt="Choosing a card back"></td>
</tr>
<tr>
<td><img src="docs/screenshots/card-tooltip.jpg" alt="A card's full text"></td>
<td width="38%">
<h3>Every card explained</h3>
Full text, keywords explained, how many you own, and the dust to craft it.
</td>
</tr>
<tr>
<td width="38%">
<h3>The Play tab</h3>
Pick a deck, an opponent and a difficulty. Wins pay dust; the day's first win pays a card.
</td>
<td><img src="docs/screenshots/play.jpg" alt="The Play tab"></td>
</tr>
<tr>
<td><img src="docs/screenshots/match-attack.jpg" alt="Choosing a target at the table"></td>
<td width="38%">
<h3>At the table</h3>
Minions stand as 3D creatures from the game. Taunt minions wear a shield. Hover the match log to see any
card played. Drag the table to move it; pull its corner to resize.
</td>
</tr>
</table>

## Controller

Tavern Cards works with a controller (handhelds, Android, Steam Deck). Press any D-pad or face button with the
card book or the table open and a gold ring shows where you are.

| | Card book | Tavern table |
|---|---|---|
| D-pad / left stick | Move the ring | Move the ring (mid-move, only legal choices) |
| Right stick | Step through every card in reading order | Step through every unit and choice |
| A / B | Select / close | Select / cancel a half-made move |
| X / Y | Craft / disenchant the card | X: hero power |
| LB, RB | Previous / next tab | LB: your hand, RB: End Turn |
| LT, RT | Previous / next page | LT: your board, RT: theirs |
| Start, Select | | Return to the Play tab, Concede |

`/tc pad off` turns it off. `/tc pad log` prints every button the game sends, which helps if one does nothing.

## Licence

The code is [GPL-3.0-or-later](LICENSE): share changes under the same licence. Releases up to v0.1.0-alpha.7
stay MIT. Bundled libraries (`Libs/`) keep their own licences. Card names and text belong to Blizzard
Entertainment; game art comes from the client at run time. A non-commercial fan project, not affiliated with
or endorsed by Blizzard Entertainment.
