<div align="center">

<img src="Media/Icon.png" alt="stevio-ui" width="128">

# stevio-ui

A minimalist total-conversion UI for **WoW Forever** (interface 16001)

</div>

The goal is to see as much of the game world as possible: everything that
matters sits in one cluster at the bottom centre, everything else stays hidden
until it is needed, and as much as possible can be done from the keyboard.

> **This is an all-or-nothing UI.** On first load it asks for permission to
> overwrite your **keybindings, graphics/interface settings (CVars), action bars
> and Edit Mode layout** account-wide. Your previous settings are backed up first;
> `/sui restore` brings them back, deletes the `stevio-ui` Edit Mode layout and
> disables the addon. Declining disables the
> addon right away.

## Features

- **Look** – two color themes with the same shapes, picked with `theme` in the
  settings window's start or appearance page (`/reload` after a change): **Night violet** (`violet`, the
  default: violet tinted black, a muted dark violet accent) and **Dusk**
  (`dusk`: blue-grey tinted black, old gold accent). Panels have a black border, a faint glass edge (not
  on the chat and the mark bar) and a soft shadow, text a drop shadow instead of an outline, bars a light shade
  from top to bottom and a background tinted in their own color. The accent
  only marks active things: the shown chat channel, the active action set,
  checked buttons and stances, the cast bar, the target's raid symbol and the
  notch button whose window is open.
- **Unit frames** – player, target, focus, pet and target-of-target as slim
  bars with health text ("12.3k · 87%"), own cast bars with spell name and
  remaining time (focus has a smaller one), combo point segments, your own
  debuffs on the target in a row above it and all of the target's buffs
  (also another player's) in rows of eight above those; hovering one shows
  its tooltip.
- **Group grid** – up to 40 players; class colours, the name at the top left
  (dark on priests, rogues and hunters), tank and healer icons at the top
  right (main tank and main assist instead, when set in a raid), up to three
  debuffs on the right (dispellable ones first, with a blue edge), your own
  HoTs and buffs at the bottom left, a small badge at the bottom right for a
  ready check answer, a pending summon or resurrection, resource, incoming heals
  and absorb shields, range, death ("DEAD"/"OFFLINE"), aggro and target highlight.
  Left-click a cell to target that player, right-click for their menu; the
  ping key works on cells like on Blizzard's raid frames.
- **Keyboard healing** – the arrow keys (`keys` in the keyboard healing
  options; they lose their normal binding) move a cursor over the group grid and set
  your real target, so heals can be cast without a mouse. Works in combat.
  While your target isn't friendly, the first press only returns to the
  cursor's player; moving starts with the next one.
  When you target something else (an enemy, loot, nothing), the cursor stays
  on its cell with a thinner, dimmer border. A group member targeted another
  way (clicked in the world, a party targeting key) gets the cursor; in combat
  it follows only once the fight is over, as the game doesn't let addons
  compare units there.
- **Flight list** – flight masters get a list of the reachable destinations
  next to the map, sorted by name with their cost (none for free flights);
  click one to fly there. Hovering one highlights it on the map with its
  route, as hovering it there does. A list taller than the map scrolls.
- **Group finder** – searching by hand in Blizzard's group browser (search
  button, category, activity reset, an activity group in the activity
  dropdown) finds groups of all languages, not only
  your client's, so every group listed for the same dungeon shows up. Searches
  the browser starts on its own stay Blizzard's. The list stays Blizzard's; it
  cannot tell which language a group speaks.
- **Action bars, menu and bags** – Blizzard's secure buttons, stripped down and
  placed via a dedicated Edit Mode layout named `stevio-ui`.
  Two columns of 12 buttons on the right screen edge (bars 4 and 5, no
  keybindings) hold emotes, consumables and the like.
  Learning a spell or switching spec no longer drops spells into free slots
  (the profile sets `AutoPushSpellToActionBar` to 0, "Add new spells to bars"
  on the game page; a spell the client still pushes is taken off again).
- **Action sets** – switchable sets of actions for the same bars, e.g.
  "Leveling" and "Healing" (`sets` in the action bar options). The button left
  of the bars (left click: next set, right click: previous set; or
  `/sui bars <name>`, or a key) switches all bars and pages at
  once, out of combat only; slots and keybindings stay the same, only the
  spells, items and macros in them change. Pages 11-12 (slots 121-144), which
  the game fills for vehicles, possess and override bars, are left alone and
  not saved. Leaving a set remembers what its
  bars hold, so a set is edited simply by changing the bars while it is active.
  A set used for the first time starts as a copy of the current bars. Sets are
  stored per character; actions that can't be placed right now (e.g. a talent
  that isn't learned) stay in the set for later. Each switch names them with
  their slot (a deleted or renamed macro counts as such an action);
  `/sui bars forget` drops them from the active set (so does putting
  something else in their slot). Sets are kept by name: removing or reordering
  names leaves every set with its own actions. A renamed set starts as a new
  one, and the old name's actions come back when the name is added again. If
  the active set's name is removed, the bars keep it, a chat message says so,
  and the next switch saves it under its old name instead of over another set.
  The two columns on the right edge are left
  alone by every switch (`sharedBars` in the action bar options).
- **Minimap** – square, borderless, mouse-wheel zoom, the looking-for-group
  button in its lower left corner, size derived from the screen. Other
  addons' minimap buttons move into the notch island (the black panel that
  opens when the cursor reaches the top of the screen), in a clickable grid
  below its other rows (`minimapButtons` in the notch options). The zone name
  and the time sit on a dark fade along the map's top edge (`showZone`,
  `showClock`); the time, here and in the notch island, follows Blizzard's
  clock options (12 or 24 hours, local or server time). The tracking icon stays at the top left, the mail icon moves
  to the lower right corner, the vehicle leave button sits below the map.
  `,` hides the whole lower right corner (the map with its icons, the mark
  toolbar and the micro menu) and shows it again; the choice is kept across
  sessions. The vehicle leave button stays.
- **Notch island** – a black panel with round bottom corners that grows out of
  the notch when the cursor reaches the top of the screen (not while
  mouselooking, nor while loot roll cards hang below the notch) and hides again shortly after it leaves: level and XP bar with
  rested XP, the watched reputation, zone with coordinates, then a grid of
  gold, free bag slots, lowest durability (yellow/red when low), time, FPS and
  latency, online friends and guild members, and below the players, notes and
  loot roll buttons and the other addons' minimap buttons (muted until hovered).
- **Tooltip** – Blizzard's default tooltip position is moved above the minimap
  and the mark toolbar. Hovering a unit frame or a group grid cell shows that
  unit's tooltip there (`unitFrames` in the tooltip options).
- **Objective tracker** – hidden at login (`shownOnLogin`), toggled with `-`
  or the badge at the right screen edge, placed below the auras.
- **Mark toolbar** – shown on top of the minimap, right aligned (or higher,
  above the target's auras, where it would cover them on narrow screens or
  at a high UI scale), with the default tooltip position above it: the eight raid symbols (skull
  first) and a clear button. Left click puts the symbol on the target or
  takes it off again (the target's symbol has an accent edge, the others are
  muted until hovered and dimmed while there is nothing to mark), left click
  on clear unmarks the target.
- **Channel chat** – chat is organised in channels like
  Slack/Teams, with a persistent per-character history and a date line before
  the first message of each day (`dateFormat`):
  - "Main" shows party, instance, raid, guild, whispers and emotes together
    (each switchable in `main.channels`, say and yell too), each
    line tagged with its channel (`[Party] Bob: pull`, the name in that
    channel's colour like everywhere, the text white), so there's no
    switching back and forth; the single channels stay too. Its unread count
    is that of its lines and reading it reads them. Typing in Main answers in the channel
    of the latest line (named in the header, `Main > Party`), kept while
    typing; clicking a line's tag writes to that channel instead (`main`);
  - party, raid and instance; guild (with officer chat, Guild Discord and the
    message of the day); one channel per community stream; one per whisper
    partner; "Nearby" with say, yell (in the yell colour) and emotes such as
    `/e` and `/dance`, so a role-play scene reads in one place; writing there
    says, `/y` and `/e` work too;
  - one channel per chat channel, by its full name: zone channels such as
    General and LocalDefense one per zone ("General - Elwynn Forest"),
    Trade and the other channels in `cityChannels` one wherever they are
    joined, and every custom channel its own;
  - "NPC" collects NPC and boss speech, "Loot & Progress" loot (also other
    players'), money, currencies, XP, honor, reputation, skill-ups,
    achievements and level-ups, and "System" everything else Blizzard's chat
    shows (players coming online or going offline, AFK replies, channel
    notices, `/raidinfo` without lockouts, the battleground's summary of who
    joined or left, ...) together
    with addon output (also lines written straight into Blizzard's chat
    window): `/sui` replies open that channel, other addons' output only
    counts as unread. "Notices" keeps
    what other players craft nearby out of System: it never counts as unread
    or opens the chat. These four are read-only and coloured like Blizzard's chat.
    Like in Blizzard's chat, message filters (Blizzard's own and other
    addons' spam filters) can hide or change a line; lines hidden from addons
    during the chat lockdown aren't filtered.

  The boxed input line at the bottom of the channel view writes to the shown
  channel; while empty it says where to ("Write to Bob ..."). Typing (Enter,
  or a click on the line) happens in Blizzard's own input box, which sits on
  that line, so everything is sent by Blizzard's code: chat, whispers, emotes
  and every slash command. The box is only ever opened by the game, never by
  the addon (that left Blizzard's chat tainted, and `R` then failed in boss
  fights): a click on the line opens it only with Blizzard's chat style
  "IM" (the default); with "Classic" press Enter. The chat input key only
  shows the chat; Enter then writes. When typing starts the box is set
  to the shown channel ("Guild:" in front of the text, the border in its
  colour) and keeps it until the line is sent, also when you switch channels
  meanwhile; `/p`, `/w Name` etc. still change it. `R` answers the last
  whisper. Clicking a player's name in a message opens the whisper channel
  with them (while typing, the line goes there; otherwise Enter writes there
  next); right click opens a menu to whisper or invite them. Battle.net
  names and chat channel names in a message aren't clickable (Blizzard would
  open its input box for them).
  The channel list has headings: chat channels come grouped by name ("General"
  with one row per zone, other channels under "Channels"), the read-only
  channels under "Log". A click on a heading shows the lines of all channels
  under it together, by time and each tagged with its row's name ("Tanaris",
  "NPC"); it's read-only, and a click on a chat channel's tag there opens
  that channel. Unread counts sit in a small pill at the right of a
  row; the shown channel (or heading) is marked with a line in the accent color.
  The `✕` that shows on a row under the cursor deletes any channel but guild
  and Main with its history. Nearby, chat
  and community channels, NPC, Loot & Progress and System only count as unread
  unless their lines show in Main. Hidden by default, toggled by key or by the badge at the left
  screen edge, whose three segments light up on new whispers, group (party,
  raid, instance) or guild messages; hovering it lists the unread lines by
  kind of channel. A new message doesn't pop up the hidden
  chat: it shows for a few seconds as a line of text where the chat sits,
  without a background (up to three, the newest at the bottom; a long message
  wraps, and older ones drop out once they no longer fit where the chat sits;
  a line under the cursor stays, a click opens the chat on its channel;
  `preview`). Only
  `/sui` replies open the chat, on System, until it hides again; then it goes
  back to the channel shown before, unless you opened the chat or picked a
  channel meanwhile. The open chat's background is see-through and turns
  nearly solid while the cursor is over it or you type (`openAlpha`,
  `activeAlpha`), so it doesn't cover the game like a black block yet reads
  well when you want it. The chat starts on Main and otherwise reopens on the channel
  last shown. Raid warnings and officer chat are marked `[RW]` and
  `[O]`. During boss fights and PvP matches the game hides chat
  from addons (the chat lockdown; a line in System says when it starts and
  ends, `logLockdown`): those messages still show in the open chat, but
  without clickable names or links and not in the preview lines, and they are
  only saved once the lockdown is over (until then the history holds
  "… (readable after the fight)"). Whispers from then show in Main and move
  into their whisper channel afterwards. During the lockdown the input box
  isn't set to the shown channel: write with `/p`, `/g`, `/w Name` or `R`.
  The mouse wheel scrolls (`scrollStep`), and the Copy button in the header
  shows the channel as plain text to copy. Blizzard's chat windows stay
  hidden; its chat toasts (e.g. a Battle.net friend coming online) pop up
  right under the channel view.
- **Loot ticker** – your own last 24 looted items, currencies and gold above
  the bags, with icon, name in quality colour and count; gold is shown with
  coin icons on one line. Other players' loot and group loot rolls are not
  listed (rolls have their own cards, see Loot rolls); an item you win shows
  up as your own loot. New loot enters at the bottom and pushes older lines
  up; when all rows are taken the oldest drops out, and every line fades out
  slowly after a few seconds. Looting more of something still listed adds to
  that line. Loot the game hides from addons during a boss fight is listed
  once the fight is over.
- **Loot rolls** – a card for every group loot roll you are offered, below the
  notch (it slides down under the notch island if that was open already; while
  cards show, the island doesn't come up), in place
  of Blizzard's Need/Greed/Pass popup: icon, name in quality colour with a
  stripe of that colour on the left, a timer bar and three buttons, Need ·
  Greed (or Transmog, when the item allows it) · Pass. A small badge in the
  top right corner of each button counts how many in the group chose it so
  far (Greed and Transmog together). A choice the game
  doesn't allow is greyed out, its reason shows on hover. Several drops stack
  up, rolls still to answer on top. Once you rolled, the card shrinks to the
  result: the winner ("You win" in green) and the three best rolls plus
  yours (ranked like the game picks the winner: Need, then Transmog, then
  Greed, then the number), filled in from the loot history; after a pass it
  is dimmed. On a bind-on-pickup item the card stays open until you confirm
  in Blizzard's dialog, so after Cancel you can still choose. It fades
  out 15 seconds after the winner is known (not while the cursor is on it);
  ✕ closes it earlier. Hover shows the item, shift-click links it. The dice
  button in the players window's title bar opens the roll history in the loot ticker's
  place: every decided roll, newest first, under a header per boss
  (boss · instance · date); a click on a drop lists everyone's choice and
  number. It has a search (item, boss or player), a "Mine" filter (drops you
  rolled on or won) and a Clear button (cleared drops don't come back after
  a `/reload`); the history is kept per character.
  `replaceBlizzardRolls = false` brings Blizzard's popup back (after
  `/reload`); the cards then appear once you rolled there.
- **News band** – a thin band below the notch that only shows while there
  is news, running from right to left: `Sold: Linen Cloth +++ Sold: Copper
  Ore +++`. For now it announces your sold auctions, wherever you are (the
  game's "A buyer has been found …" message; `auctionSold`). Each source has
  its own lifetime: a sold auction stays 60 seconds (`auctionSoldDuration`).
  The band is the least important thing up there: while the notch island is
  open or roll cards show it hides, and that time doesn't count.
  Click-through, no interaction. Lifetime, width, font size, speed and
  separator take effect at once from the settings window; `/sui news`
  shows two sample items to try them.
- **Mailbox** – a line at the top of the inbox with the gold in all letters
  together ("Gold in 3 letters: 12g 50s"); with more letters than the client
  loads at once (50), it says the sum covers only those. Clicking the line
  takes only the gold out of the letters, one after the other like
  Blizzard's "Open All"; items stay, cash on delivery and GM letters are
  skipped.
- **Quest rewards** – on the turn-in page with at least two item choices,
  a gold coin marks the one with the highest vendor value (sell price × count).
- **Fast loot** – with auto loot on (inverted while the auto loot key is held,
  like Blizzard's), everything is taken at once as soon as the loot is ready;
  the loot window stays hidden. Whatever can't be taken (full bags, a bind
  confirmation, locked master loot) shows it after `revealDelay` seconds.
  Auto loot off, or `enabled = false` in the fast loot options, loots as usual.
- **Players** – a player database (button in the notch island, or
  `/sui players`): everyone you group with is recorded, one session per time
  together with the date, the role, the place (the instances entered, or else
  the open-world zone) and the bosses killed and wipes. Rate each session with
  1–5 stars, change its role, add a comment, and keep one note per player; the
  list and the player's tooltip show the average of the rated sessions,
  overall and per role. Each player's page also shows the groups and time
  together, the items they won in your groups (from the roll history, also
  per session) and how often they chose Need, Greed or Pass; the tooltip shows
  the loot line too (`lootInTooltip`). After leaving a group (once out of combat) a
  small popup offers to rate its players ("Later" closes it; a large group
  first says how many, with "Rate all"), and a rated or noted player
  joining your group gets a chat line. "Player info" in the chat's name menu
  and in the right-click menus of players opens a player. Players without a rating or note are deleted after 90 days
  (`keepUnratedDays`); rated ones stay.
  *Blocked guilds* (`blockedGuilds`, Lua patterns in the Players options):
  players seen in such a guild are marked in the players list for good, also
  after they leave it, with a red warning when first seen, when they join your
  group and under each of their whispers, naming the guild and the pattern.
  Account-wide.
- **Notes** – a window (`/sui notes`) with two
  tabs. *Items*: free text per item type, shown in its tooltip; Alt+right-click an
  item in your bags or bank (or drop it on the list) to write or remove it.
  *Notes*: plain notes. All notes are account-wide. The window opens where
  it was dragged to.
- **Wardrobe** – gear sets (e.g. "Heal" and "Tank" for a dual-spec paladin)
  as a mannequin beside the bags, or beside the bank while it is open: one
  tab per set, the slots like on the character sheet (without shirt and
  tabard; slots the client has only for some classes, such as a ranged or
  relic slot, appear where they exist). Drag an item from the bags or bank onto
  the mannequin to put it into the shown set, without equipping it; dropped
  next to the slots it goes where it fits. Right-click empties a slot. Each
  slot shows whether its item is worn (a small dot), in the bank (`B`) or
  missing (red edge, e.g. sold or mailed). `+` adds a set holding what you
  wear; the buttons in the middle put the set on (out of combat), take over
  the worn gear, rename and delete it, and at the bank fetch the set's items
  from the bank or store the other sets' items in it. Putting a set on also
  saves it as a Blizzard equipment set of the same name (only its slots).
  The set is changed only by you, not by swapping gear by hand. In the bags
  and bank a set item shows only the initials of its sets on a dim cover
  (`coverSetItems`); hovering shows the item. It still takes its bag slot,
  and the free-slot count says so. At a merchant a click on a set item
  does nothing, so it can't be sold (`blockSelling`; it can't be dragged
  there either). While the mailbox, trade, the auction house or a spell
  aimed at an item (disenchanting) is open, set items turn red and their
  tooltip warns, and deleting one warns in the chat (`warnings`); the game
  doesn't let addons block those. Every tooltip names the item's sets. A key
  puts on the next set; sets are stored per character.
- **Auras** – Blizzard's own, compacted to two rows of buffs and two rows of
  debuffs in the top right corner, both ending at the same right edge, with
  the two right edge bars and the objective tracker below them. Blizzard's
  external defensives (when its option is on) go right below the debuffs.
  Changing the aura or action bar icon sizes in the settings moves what
  depends on them (debuffs, bars, tracker, unit frames, group grid), except
  positions you set yourself.
- **Damage meter** – Blizzard's damage and healing meter (`damageMeterEnabled`
  in the profile) on the left below the chat, as wide as the chat
  (`matchChatWidth`, at most 600; after a change of UI scale or window size
  once out of combat) and 210 high, with the loot ticker between
  it and the bags; it moves along when the chat gets taller or shorter. Its
  look is set through Blizzard's own Edit Mode settings: thin bars (`style`),
  `barHeight`, `padding`, `textSize` and no background of its own
  (`backgroundAlpha`); the chat's panel (background, border, shadow) sits
  behind each of its windows instead (also the extra ones opened from its
  menu; not while one is minimized). It hides while the chat is hidden and
  comes back with it (`hideWithChat`; in combat only once the fight is
  over); in Edit Mode it stays shown.

## Assumptions

stevio-ui is built for one setup; its defaults in code are the author's, and
the settings window (see Configuration) changes them for yours:

- **German keyboard layout** – some keys are chosen for it (`Y`/`Z` are
  swapped compared to US).
- **UI scale around 0.8** (≈ 960 UI units screen height). At higher scales the
  40-player grid overlaps the loot ticker and the damage meter on the left.
- **The bundled keybinding and graphics profile is the author's own.** Change
  `Modules/Settings/Profile.lua` (or generate your own with `/sui export`) to make
  it yours.

## Installation

Install from CurseForge, or copy the `stevio-ui` folder into the
`Interface/AddOns/` folder of your WoW Forever client. Accept the dialog on
first login.

## Keys

| Key | Action |
| --- | --- |
| Arrow keys | Move the group grid cursor (sets your target) |
| `.` | Toggle chat |
| `R` | Answer the last whisper (`Shift-R`: whisper the last one you wrote to) |
| *(unbound)* | Chat: show (Enter writes), next / previous channel |
| `-` | Toggle objective tracker |
| `,` | Toggle the lower right corner (minimap, mark toolbar, micro menu) |
| `F12` | Game console (`consoleKey` in the settings options) |
| *(unbound)* | Next action set |

## Commands

| Command | Action |
| --- | --- |
| `/sui bars [name\|number\|next]` | List the action sets or switch to one |
| `/sui bars missing` | List the actions the active set could not place |
| `/sui bars forget` | Drop those actions from the active set |
| `/sui players [name]` | Toggle the players window, or open that player |
| `/sui players reset` | Empty the player database (asks first) |
| `/sui notes [item link]` | Toggle the notes window, or edit the note of that item |
| `/sui wardrobe [set]` | List the wardrobe's sets, or put that set on |
| `/sui errors` | Show stevio-ui's logged Lua errors, kept across sessions (`/sui errors clear` empties the log) |
| `/sui config` | Open the settings window (so does `/sui` alone) |
| `/sui reset` | Reset all options to the defaults in code |
| `/sui export` | Export your current bindings and settings as a profile (also saved to `StevioUIExport` in the WTF folder) |
| `/sui apply` | Re-apply the profile |
| `/sui restore` | Restore the settings from before stevio-ui, delete its Edit Mode layout and disable it |

For trying things out and troubleshooting (listed apart on the settings
window's start page as well):

| Command | Action |
| --- | --- |
| `/sui test 1-40` | Preview the group grid with that many players (e.g. 5, 10, 25, 40); `/sui test` alone turns it off |
| `/sui loot` | Preview the loot ticker with a few items from your bags |
| `/sui news` | Show two sample items in the news band |
| `/sui rolls` | Preview two roll cards (with an item from your bags) and the roll history with made-up entries |
| `/sui roll [1-5]` | Simulate group loot rolls without a group: that many drops from your bags, made-up group members roll along, the buttons work but don't really roll; `/sui roll history` shows the simulated results in the history window (not saved) |

`/sui` alone opens the settings window, whose start page lists all commands;
an unknown command lists them in the chat. `config`, `reset`, `export`,
`apply` and `restore` only exist once you have accepted the first-login dialog. `test`,
`loot`, `news`, `rolls`, `roll`, `bars`, `players`, `notes` and `wardrobe` say so when their
module is turned off.

## Configuration

The defaults live in code: every module has a `Config.lua` (`enabled = false`
turns it off), the global look lives in `Core/Config.lua`, all positions in
`Core/Layout.lua` (including which action bars are styled and placed: each
entry of `actionBars` names its Edit Mode bar) and the keybindings and graphics settings in
`Modules/Settings/Profile.lua`.

The settings window (`/sui config`, `/sui` alone, the gear in the notch
island, or the button in Options → AddOns → stevio-ui) changes them
account-wide without touching the code. Every setting explains itself: name,
a help text and a control (switch, slider, dropdown, colour, list, position);
changed values carry a dot, their default and a reset. Module pages are
grouped by category with sections, a live preview of the group grid and test
buttons; technical values are folded under "Advanced". A search finds
settings by name, explanation and value. System pages edit the keybindings
(with key capture and conflict hints), the graphics and game settings (with
readable names, and the raid variants following the normal values unless
switched off) and the profile: when it was applied, the backup with a
restore, all your deviations, sharing your settings as text with another
character, and resetting everything. Option changes take effect after a
reload (a bar at the bottom counts them); keys and game settings at once.
Keybindings and settings changed in Blizzard's own menus are kept as well
instead of being reverted at the next login. `/sui reset` goes back to the
code. See [docs/settings.md](docs/settings.md) for how the window is built
and how a module adds its settings.

## Development

`tests/run.sh` runs what CI runs on every push: a syntax check, luacheck,
StyLua's format check and the unit tests in `tests/`. `nix develop` (or direnv)
provides the tools. A new addon file goes into `stevio-ui.toc` too;
`tests/toc_test.lua` fails otherwise. The tests share their fakes of the
client (widgets, `hooksecurefunc`, combat lockdown, secret values) through
`tests/helpers.lua`.

## License

[MIT](LICENSE)
