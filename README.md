<div align="center">

<img src="stevio-ui/Media/Icon.png" alt="stevio-ui" width="128">

# stevio-ui

A minimalist add-on to Blizzard's UI for **WoW Forever** (interface 16001)

</div>

The goal is to see as much of the game world as possible with Blizzard's own
UI: stevio-ui adds a few things on top of it and otherwise stays out of the
way.

> **stevio-ui never changes your game settings.** It writes no CVars, no saved
> keybindings and none of your Edit Mode layouts: what you set up with
> Blizzard's tools stays as it is. The exceptions are
> `AutoPushSpellToActionBar` (see No auto-push), which the game offers no
> option for, and the optional `stevio-ui-layout` part, which switches the
> Cooldown Manager profile with the talent group and writes (and saves as
> active) an Edit Mode layout of its own, "stevio-ui"; turn that part off to get
> Edit Mode back as you left it. Its own keys (`,` `.` `-` and the arrow
> keys) are override bindings that last only while the addon runs.
> `tests/no_settings_writes_test.lua` fails if code that writes any of these
> comes back.

## Addons

stevio-ui comes as one download with several addons: the core `stevio-ui`,
which every other part needs, and parts you can turn off one by one in the
game's AddOns list.

| Addon | What's in it |
| --- | --- |
| `stevio-ui` | The core: theme, `/sui`, error log, session keys. Shows nothing on its own |
| `stevio-ui-chat` | Channel chat, the damage meter hiding with it |
| `stevio-ui-notch` | Notch island, news band, XP and reputation bars, player frame |
| `stevio-ui-loot` | Loot rolls, loot ticker, fast loot |
| `stevio-ui-maps` | Maps, mark toolbar, objective tracker |
| `stevio-ui-wardrobe` | Wardrobe |
| `stevio-ui-healing` | Keyboard healing |
| `stevio-ui-tweaks` | Mailbox, quest rewards, group finder, no auto-push |
| `stevio-ui-layout` | The Edit Mode layout "stevio-ui" from code (centred combat column), Cooldown Manager profile per talent group, `/sui layout dump` (read-only) |

## Features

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
  unless their lines show in Main. Hidden by default, toggled by `,` or by the badge at the left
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
- **Damage meter** – Blizzard's damage and healing meter hides with the chat
  (`,`) and comes back with it (`hideWithChat`; in combat only once the fight
  is over); in Edit Mode it stays shown. Its look and place are Blizzard's.
- **Notch island** – a black panel with round bottom corners that grows out of
  the notch when the cursor reaches the top of the screen (not while
  mouselooking, nor while loot roll cards hang below the notch) and hides
  again shortly after it leaves: level and XP bar with rested XP, the watched
  reputation, zone with coordinates, then a grid of gold, free bag slots,
  lowest durability (yellow/red when low), time, FPS and latency, online
  friends and guild members. Below them sit Blizzard's mail icon (only while
  you have mail, `mail`; the looking-for-group eye stays where Edit Mode puts
  it), the
  other addons' minimap buttons (muted until hovered, `minimapButtons`) and
  Blizzard's micro menu and below it Blizzard's bag buttons, both shrunk to
  fit (`microMenu`, `bagsBar`; the empty bag bar stays invisible where Edit
  Mode puts it, so whatever hangs off it doesn't move). The time follows
  Blizzard's clock options.
- **Maps** – `.` switches between Blizzard's minimap, its zone map and
  neither; the choice is kept across sessions. While Edit Mode is open the
  minimap shows anyway, so it can be moved. The minimap is Blizzard's own,
  round and unchanged, where Edit Mode puts it (when switched away its frame
  only turns invisible and ignores the mouse, so frames snapped to it in Edit
  Mode stay where they are; the map inside it is hidden, which takes your
  position arrow with it). The zone map (Blizzard's, the one `Shift-M`
  opens; `Shift-M` switches to it and back as well) gets a panel look,
  a size of its own (`zoneMap` in the maps options), mouse-wheel zoom and
  follows you while zoomed in.
- **XP and reputation bars** – Blizzard's bars turn invisible and ignore
  the mouse, since the notch shows both (`statusBars`). They stay where Edit
  Mode puts them, so frames snapped to them keep their place, and they show
  while Edit Mode is open so they can still be moved.
- **Player frame** – Blizzard's player frame keeps only its portrait (and
  the small icons on it), for the right-click menu on yourself: the health
  and mana bars, the frame's border art, name, level and the class resources
  under it (combo points, runes, ...) turn invisible and ignore the mouse,
  also in Edit Mode (`playerFrame`). The frame itself is left alone: it stays
  where Edit Mode puts it, can still be moved there, and a click where the
  bars were still reaches it like one on the portrait.
- **Mark toolbar** – on top of the shown map, right aligned (below it where
  the map sits at the top of the screen): the eight raid
  symbols (skull first) and a clear button. Left click puts the symbol on the
  target or takes it off again (the target's symbol has an accent edge, the
  others are muted until hovered and dimmed while there is nothing to mark),
  left click on clear unmarks the target. It hides when neither map shows.
- **Objective tracker** – Blizzard's, where Edit Mode puts it; hidden at
  login (`shownOnLogin`) and toggled with `-` (in combat it turns invisible
  at once and really hides once the fight is over). It only shows while it
  has something to track, and always while Edit Mode is open. In Blizzard's
  default position it only turns invisible and still takes clicks there:
  hiding it there would make Blizzard's own layout of the right side fail in
  fights. Move it anywhere in Edit Mode and it really hides.
- **Keyboard healing** – the arrow keys move between Blizzard's raid or party
  frames and target the player there, so heals can be cast without a mouse;
  Blizzard's target highlight shows where you are. Movement follows where the
  frames are on screen, whatever Blizzard's layout options. Works in combat.
  While your target isn't friendly, the first press only returns to the last
  player; moving starts with the next one. A click on a frame or a group
  member targeted in the world continues from there (the latter only once out
  of combat). The arrow keys lose their normal use (turning) while the addon
  runs.
- **Loot ticker** – your own last 24 looted items, currencies and gold on top of
  Blizzard's bags bar (wherever Edit Mode puts it), with icon, name in quality colour and count; gold is shown with
  coin icons on one line. Other players' loot and group loot rolls are not
  listed (rolls have their own cards, see Loot rolls); an item you win shows
  up as your own loot. New loot enters at the bottom and pushes older lines
  up; when all rows are taken the oldest drops out, and every line fades out
  slowly after a few seconds. Looting more of something still listed adds to
  that line. Loot the game hides from addons during a boss fight is listed
  once the fight is over.
- **Loot rolls** – a card for every group loot roll you are offered, below the
  notch (and below Blizzard's XP bar where it runs across the top), in place
  of Blizzard's Need/Greed/Pass popup: icon, name in quality colour with a
  stripe of that colour on the left, a timer bar and three buttons, Need ·
  Greed (or Transmog, when the item allows it) · Pass. A small badge on each
  button counts how many in the group chose it so far. A choice the game
  doesn't allow is greyed out, its reason shows on hover. Several drops stack
  up, rolls still to answer on top. Once you rolled, the card shrinks to the
  result: the winner ("You win" in green) and the three best rolls plus
  yours; after a pass it is dimmed. On a bind-on-pickup item the card stays
  open until you confirm in Blizzard's dialog. It fades out 15 seconds after
  the winner is known (not while the cursor is on it); ✕ closes it earlier.
  Hover shows the item, shift-click links it. `replaceBlizzardRolls = false`
  brings Blizzard's popup back (after `/reload`).
- **News band** – a thin band below the notch (and Blizzard's XP bar at the
  top) that only shows while there is news, running from right to left:
  `Sold: Linen Cloth +++ Sold: Copper Ore +++`. For now it announces your
  sold auctions (`auctionSold`); a sold auction stays 60 seconds
  (`auctionSoldDuration`). While the notch island is open or roll cards show
  it hides, and that time doesn't count. `/sui news` shows two sample items.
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
- **Group finder** – searching by hand in Blizzard's group browser (search
  button, category, activity reset, an activity group in the activity
  dropdown) finds groups of all languages, not only
  your client's, so every group listed for the same dungeon shows up. Searches
  the browser starts on its own stay Blizzard's. The list stays Blizzard's; it
  cannot tell which language a group speaks.
- **No auto-push** – new spells no longer land on your action bars by
  themselves: the `AutoPushSpellToActionBar` CVar is set to 0 at login when
  it isn't already (the game has no option for it in its menus), and a spell
  the game still pushes is taken off the bar again. `enabled = false` in its
  options leaves the CVar alone.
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
  saves it as a Blizzard equipment set of the same name (only its slots;
  an equipment set of yours with that name is left alone).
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
- **Cooldown Manager profile per talent group** – Blizzard switches the
  Cooldown Manager profile per specialization only, and Forever has one
  specialization per class, so its two talent groups never switch. Below
  Blizzard's Cooldown Manager window two dropdowns ("Primary talents",
  "Secondary talents") pick the profile for each group; the active group's
  label is bright. On a talent-group switch, and at login, the picked profile
  is activated the way Blizzard's own dropdown does it (out of combat;
  this saves the Cooldown Manager data, an exception to "never write the
  player's settings" the player chose). A switch from an addon leaves
  Blizzard's bars failing in combat until a reload, so a small window asks
  for one ("Reload now"); after it Blizzard starts with the picked profile. "Don't switch" leaves a group alone;
  a deleted profile or one of another class is never switched to. Picks are
  stored per character.
- **Edit Mode layout from code** (`stevio-ui-layout`) – one calm column for
  what you act on, centred on the screen's middle in the lower third, every
  element anchored to the screen (none hangs on another): top to bottom the
  resource display, a thin swing timer line, Essential and Utility
  cooldowns, the cast bar, the tracked buff icons, one gap (4) apart. The
  resource display grows up from the column (class power), everything in the
  column is centred, so a wider or narrower Cooldown Manager bar (another
  profile, talent group or level) no longer pushes anything sideways. The
  resource display and the swing line are as wide as the Essential bar (as
  far as Edit Mode's size settings go; the cast bar only does 100–150 %).
  Player and target frame sit beside the column, mirrored, with the external
  defensives under the player frame and the tracked buff bars under the
  target frame; party and raid frames sit up left of the screen's middle. All action bars form one
  block at the bottom centre: bar 1, stance and pet bar, then bars 2–8, all
  of them visible in combat too. The rest keeps the places of the layout it started from.
  The layout is a character layout named "stevio-ui", written at login and
  again whenever what it is measured from changes (Cooldown Manager bars,
  weapons, stance/pet bar, shown action bars, screen size), only out of
  combat, only when something moved, and never while Edit Mode is open. It
  is only saved: Blizzard applies it at the next reload (applying it from an
  addon leaves the Cooldown Manager failing in combat), so a small window
  asks for one ("Reload now"; `/sui layout` says whether one is due). The
  code always wins: changes made to it in Edit Mode are overwritten. Your own
  layouts are never changed and are saved as export strings before the first
  write (`StevioUILayoutBackup`). Places and sizes:
  `stevio-ui-layout/Layout/Config.lua`.

## Installation

Install from CurseForge, or copy the `stevio-ui` folder and the `stevio-ui-*`
parts you want into the `Interface/AddOns/` folder of your WoW Forever client.
Every part needs `stevio-ui`.

Up to version 0.0.6 stevio-ui was a single addon. When you update by hand,
delete the old `stevio-ui` folder first: copied over it, its old key bindings
would show up twice in Blizzard's menu. Each character's chat history and
wardrobe sets move into `stevio-ui-chat` and `stevio-ui-wardrobe` the first
time that character logs in with them.

## Keys

The keys are set in the configs of their modules: `toggleKey` in
`stevio-ui-chat/Chat/Config.lua`, `stevio-ui-maps/Maps/Config.lua` and
`stevio-ui-maps/Tracker/Config.lua`, and `keys` in
`stevio-ui-healing/KeyboardHealing/Config.lua`. They are bound for the
session only and never saved; while the addon runs they take precedence over
your own bindings of the same keys. All commands but the arrow keys are also
in Blizzard's keybinding menu under AddOns, in a section per part, for other keys.

| Key | Action |
| --- | --- |
| `,` | Toggle the chat (and the damage meter) |
| `.` | Switch the map: minimap → zone map → none |
| `-` | Toggle the objective tracker |
| Arrow keys | Move between Blizzard's raid or party frames (sets your target) |
| *(unbound)* | Chat: show (Enter writes), next / previous channel |
| *(unbound)* | Next wardrobe set |

## Commands

| Command | Action |
| --- | --- |
| `/sui wardrobe [set]` | List the wardrobe's sets, or put that set on |
| `/sui errors` | Show stevio-ui's logged Lua errors, kept across sessions (`/sui errors clear` empties the log) |
| `/sui diag` | Read-only snapshot of the action bars, the frames they hang off and their Edit Mode state, taken now, when Edit Mode next opens and at the next login, written to the SavedVariables after `/reload` (do it twice to include the login snapshots) (`/sui diag clear` removes it) |
| `/sui layout` | Whether the stevio-ui Edit Mode layout is active |
| `/sui layout dump` | Read-only: saves the active Edit Mode layout, where every Edit Mode element is, the Personal Resource Display's parts and the Cooldown Manager profiles to the SavedVariables after `/reload`, one snapshot per class and talent group |
| `/sui loot` | Preview the loot ticker with a few items from your bags |
| `/sui news` | Show two sample items in the news band |
| `/sui rolls` | Preview two roll cards (with an item from your bags) |
| `/sui roll [1-5]` | Simulate group loot rolls without a group: that many drops from your bags, made-up group members roll along, the buttons work but don't really roll |

An unknown command lists them all. A command whose module is turned off says
so.

## Configuration

The options live only in code: every module has a `Config.lua`
(`enabled = false` turns it off) with its keys and the places of its own
frames, and the global look lives in `stevio-ui/Core/Config.lua`. There is no
settings window.

## Development

`tests/run.sh` runs what CI runs on every push: a syntax check, luacheck,
StyLua's format check and the unit tests in `tests/`. `nix develop` (or direnv)
provides the tools.

Each addon is a top-level folder: `stevio-ui` (the core, `Core/` and `Media/`)
and the parts `stevio-ui-*`, each with its modules as subfolders, its toc
and, if it has keys, its `Bindings.xml`. The parts depend on the core and
share its namespace: their files start with `local ns = StevioUI` (the core's
files get it from the client). A part loads in no known order to the other
parts, so what one part uses of another is checked for nil. A new addon file
goes into its addon's toc; `tests/toc_test.lua` fails otherwise.

`deploy.sh [AddOns folder]` copies every addon into the game, the same files
the release zip holds. A `v*` tag releases all addons together, in one zip
under one version (`.pkgmeta`). The tests share their fakes of the
client (widgets, `hooksecurefunc`, combat lockdown, secret values) through
`tests/helpers.lua`.

## License

[MIT](LICENSE)
