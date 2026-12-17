# Remaining issues

Every issue the cleanup of #31 left open was resolved in #32 (branch
`stevio-ui-32-finish-clenup`). The unit tests cover the pure parts. What they
can't cover is listed here: changes to how the addon talks to the client, which
need a check in game.

## Check in game

### Saved settings (first login after updating)
- Saved values for config keys that no longer exist are dropped from
  `StevioUIConfig.values` for good (stale options vanish from the panel).
- Chat history above `historyLimit` is trimmed at login and is gone for good.
- Migrations run once (recorded in `StevioUIConfig.migrations`):
  - `config/actionbars/...` → `config/actionBars/...`
  - `config/notch/colors/restedAlpha` → `config/notch/restedAlpha`
  - saved `layout/targetAuras/x` and `layout/focus/x` become offsets from the
    group grid's edge (old value ∓ 331)
  - a saved `layout/actionBars` list gets `bar = "MainBar"`, `"Bar2"`, `"Bar3"`
- Saved overrides of `config/actionBars/bars` and of the fixed chat channels'
  `label` are dropped, since those options no longer exist.

### Chat
- Whispers (#42) go to "First Last" without the realm: writing in a whisper
  channel (opened by a received whisper or a click on a name) and Invite in
  the name's right-click menu.
- Blizzard's hidden chat windows, tabs and input box don't catch clicks or the
  mouse wheel, also after opening a temporary window (pet battle log, popped-out
  whisper). Blizzard's chat is now re-hidden only when the visibility changes,
  with hooks on `EnableMouse` / `EnableMouseWheel` keeping it so in between.
- A Battle.net whisper from someone without account info lands in a channel
  labelled "Battle.net".
- Lines written straight into Blizzard's chat window show in System (#78):
  `/raidinfo` without lockouts, an unknown slash command, `/dump 1`, another
  addon's DEFAULT_CHAT_FRAME:AddMessage. Neither those nor `/played`, the
  message of the day or `/sui` replies show twice.
- In a battleground: the players joining at the start show as Blizzard's
  summary line ("... have joined the battle") instead of one line each.
- A spam filter addon (ChatFrameUtil.AddMessageEventFilter) hides its lines
  in Trade here too.

### Chat during fights (#94)
Typing now always happens in Blizzard's input box, which sits on the chat's
input line; our own input is gone.
- Enter in Guild, Party, a whisper channel, a chat channel (Trade, a zone's
  General) and a community: the box shows "Guild:", "Tell First Last:", ...
  in front of the text, the border takes that colour, and the line arrives
  there. In Main it writes to the channel of the latest line, or to the one
  whose tag was clicked.
- Start a line in a whisper channel, switch to Guild in the sidebar before
  pressing Enter: the line still goes to the whisper (the bug from #94).
- The addon never opens the box itself any more (that left Blizzard's chat
  globals tainted, and `R` then errored in boss fights: "ChatFrameUtil.lua:638:
  attempt to compare local 'value' (a secret string value ...)").
  - A click on the input line opens the box through the game (the invisible
    box takes the click): with chat style "IM" (Interface options, Social)
    the box opens, writes to the shown channel and nothing in the error log.
    With "Classic" the click only keeps the chat open; Enter opens the box.
  - The chat input key only shows (pins) the chat; Enter then writes.
  - A click on a name, a channel tag or "Whisper" in our name menu while not
    typing only selects that channel: the input line says "Write to ..." and
    the next Enter writes there. While typing it switches the box right away.
  - A click on a Battle.net name or a Blizzard chat channel name in a line
    does nothing (Blizzard would open its box from our click).
- Must work without error: `/reload`, click the input line (send a line or
  Escape), then receive a whisper during a boss fight, press `R`, write,
  Enter: the box says "Tell ...", the whisper is sent, nothing in the error
  log (no "secret string value ... tainted by 'stevio-ui'"). Same after Enter
  instead of the click, after a click on a name and after Players → Whisper.
- `R` answers the last whisper, also while Guild is open (the box must say
  "Tell ...", not "Guild:"). `/w First Last hi`, `/p hi`, `/dance`, `/roll`,
  `/cast`, `/sui` typed into the box work as in Blizzard's chat.
- In System and other read-only channels the line says "Write with /p, /g,
  /w Name ..." and Enter keeps the box's last target.
- The box's own frame is invisible, its text is in the chat's font and it
  covers the input line exactly; Battle.net toasts pop up under the chat.
- Boss fight (chat lockdown): System says "Chat lockdown: ..." when it starts
  and "Chat lockdown over." when it ends. Check when it is on: only in boss
  encounters, or also in other fights in instances?
- During the lockdown, party/raid/guild lines show with time, name and text in
  the open chat (and in Main), not as "… (readable after the fight)". Switch
  channels and back: they still show; emotes read "Bob waves" in the emote
  colour, yells in the yell colour. The preview lines (chat hidden) still
  say "… (readable after the fight)". If a line shows only its text without
  time and name, the client refused to join hidden text with ours; tell me.
- A whisper during the lockdown shows in Main tagged "Whisper"; after the
  fight it moves into the whisper channel (and to the end of Main).
- During the lockdown the input line says "In fight: write with /p, /g,
  /w Name or R". Most important: `/p hi`, `/g hi`, `/w First Last hi` and `R`
  then Enter must send in a boss fight. Also try a plain line after Enter
  without a slash command: it goes to the box's last target. If the game
  refuses a line, System says "The game didn't send that line during the
  fight (...)" — then tell me which line and what the box showed in front of
  the text.
- After `/reload` during a fight, the lines of that fight say "(could not be
  read)".

### Units and group
- Target auras and the focus frame sit where they did at the default spacing,
  and move with the grid when `group.spacing` changes.
- Removing player, target, pet or targettarget in the options panel loads
  without errors. The cast bars then sit under the unit's own frame (the
  player's below the combo point row, also for classes without one), and the
  minimap uses the default target width.
- Group cells refresh once per roster change on the next frame instead of
  per cell; check a 40-player raid while people join and leave.
- Your own cell stays at full alpha in combat in a raid.
- The target auras and the group cells' auras still show and update (both are
  now built by `ns.CreateAuraContainer`, in the same call order as before).
- Blizzard's party frame is now hidden by the group grid, not the unit frames.

### Units, group and keyboard healing (#112)
- Channel Drain Life or Arcane Missiles and press a spell on cooldown: the
  cast bar stays until the channel ends. A cast still ends on its own stop,
  failure or interruption. A focus that leaves visible range mid-cast drops
  its cast bar instead of standing at 0.0.
- A rogue's energy bar moves smoothly (frequent power event); target, focus
  and pet still update as before.
- Without the pet frame (removed in the options panel), the player's cast bar
  sits below the combo points instead of covering them.
- Target of target follows a target change at once.
- `/reload` in a raid: each group header has five cells (`StevioUI_GroupHeader1`
  has no `child6` attribute).
- `/sui test 25` with keyboard healing off: hovering or clicking where the
  invisible live cells sit shows no tooltip and targets nobody; after
  `/sui test` they react again (in combat, once combat ends).
- In a raid, a roster change refreshes each cell once (watch for stale names
  or auras after people join, leave or swap groups).
- Keyboard healing: arrow to the tank in group 3; someone else goes offline
  or changes group: the cursor stays on the tank (and follows the tank to a
  new cell). Target a group member with a party key or by clicking them in
  the world: out of combat the cursor jumps to their cell; in combat it does
  so once combat ends. In combat after a roster change the cursor's border
  is full exactly when its cell's player is your target.
- Group cells: main tank / main assist icons in a raid (raid menu → set main
  tank), the ping key on a cell pings that player, a ready check shows the
  answers bottom right (unanswered ones turn into a cross when it ends and
  everything clears after 11 seconds), a pending summon and a pending
  resurrection show there too.

### Other
- The action bars are styled and placed from `ns.layout.actionBars` alone.
- A channel's cast bar stays visible when it turns interruptible or not.
- `/sui loot` and `/sui test` say the module is off while it is.

### Action sets (#33)
- Switching to a set that can't place everything lists each missing action with
  its slot and name instead of only a count. `/sui bars missing` lists them
  again, `/sui bars forget` drops them; the next switch then reports nothing.
- Spells a talent replaces (e.g. a healing spell whose slot shows the upgraded
  version) are placed via the spell they replace instead of being reported as
  missing. Check that such a slot shows and casts the upgraded spell.
- Sets are stored by name now. On the first login after updating, the saved
  sets (`StevioUIActionSets`, stored by list position before) keep their
  actions under the names at those positions, and the button shows the same
  active set as before.
- Removing the active set's name from `sets` and reloading prints a chat
  message; the bars stay as they were, and the next switch leaves the other
  sets' actions untouched.
- A macro deleted after a set was saved is listed as missing on the next
  switch to that set; its slot stays empty instead of getting another macro.
- `/sui bars Next` (any case) switches; with the action bars off, `/sui bars`
  says they are turned off.
- Switching sets while in a vehicle or on an override bar (or switching
  right after leaving one) leaves the vehicle's actions as they are; sets no
  longer save or restore pages 11-12 (slots 121-144), also not from sets
  saved before.

### Action button tints
- Pressing an action key shows the flat pushed tint inside the button, also
  after Edit Mode applied the layout (after login, after switching layouts),
  not Blizzard's larger frame. The hover and checked (active stance) tints
  don't overhang the button, also on the stance and pet bars.

### Minimap shape (#62)
- The map is square and north up again after a login and after a `/reload`,
  even though the strip experiment (#60) left the saved `rotateMinimap` CVar
  on. Turning "Rotate Minimap" on in Edit Mode is undone and the map stays
  square. Unverified: the exact name `CVAR_UPDATE` passes for the CVar. The
  square mask follows every call of Blizzard's `UpdateMinimapConfig` (hooked)
  instead of a 0.2 s timer.

### Minimap mail icon (#95)
- With unread mail, the mail icon stays at the map's lower right after
  hiding and showing the corner with `,`, after Alt-Z twice and after a
  cinematic. Blizzard's mail frame cleared its icon whenever the map was
  hidden and only set it again on the next mail event; it is now set again
  as soon as the map shows. Also check: corner hidden at login, then shown.
- Unverified: whether `HasNewMail()` itself turns false after visiting the
  mailbox while some mail is still unread. If the icon still goes away right
  after closing the mailbox, that is Blizzard's own rule, not the hiding.
- Still missing at times after that fix (#101). Blizzard's frame only shows
  the icon when a mail event finds no animation, or when an animation
  finishes; an animation that is stopped (map hidden while it plays,
  restarted by the next mail event) left it hidden. The icon is now set
  again after every mail event and whenever an animation finishes or stops,
  and the indicators sit 5 levels above the map, like the tracking button,
  so pins of other addons can't cover them. Check: mail arrives while the
  corner is hidden, then show it; hide the corner during the icon's
  animation. Unverified which of these was the actual cause.

### Target buffs (#96)
- Target another player (and an NPC): all of their buffs show right of the
  group grid, above the row of your own debuffs, in rows of eight growing
  upwards; also in combat, and they change with the target.
- The rows wrap through the container's line size (`maxLineSize`, Blizzard's
  flow layout ignores the container's own size): with 9 or more buffs the
  ninth starts a second row above the first, 2 units apart, not a single
  long row running into the minimap.
- Hovering one of the target's buffs or own debuffs shows Blizzard's aura
  tooltip, also in combat (secret auras); a click on them does nothing.

### Mark toolbar (#52)
- The toolbar sits on top of the minimap, right aligned (#56); on narrow
  screens, where the map is less wide than the toolbar, it reaches past the
  map's left edge. Where it would cover the target's auras (e.g. 1920x1080
  at UI scale 1.0) it sits above them instead (`Geometry.Corner`). Tooltips,
  including the toolbar's own, open above it.
- The chat is back at the top edge. A chat position saved in the options
  panel keeps its old y (30 units lower); reset it there.
- Left click on a symbol marks the target, again takes the mark off; it also
  works in combat. The target's symbol is outlined, also when another player
  sets it. Clear unmarks the target.

### Code validation against Blizzard's UI (#71)
- Cast bar: pressing another spell during a cast ("Another action is in
  progress") no longer hides the bar; stops now need the cast's own castID,
  like Blizzard's casting bar. Check on target/focus in combat too (castIDs
  may be secret there; then every stop hides the bar as before).
- Group cells reread their auras when a token is handed out again (party3
  becomes party2 after someone leaves): no stale debuffs or HoTs.
- A typo in an aura filter in the options (e.g. `HARMFUL|RAD`) reports an
  error and leaves that one aura group empty; the cells keep working.
- Health bars take the class color as soon as a member's name arrives.
- Ctrl/Alt+click on a player name in the chat view whispers through
  Blizzard's input box instead of raising an error.
- Writing in a chat channel (e.g. Trade) after a relog goes to the channel's
  current number, also before anyone said something there.
- An AFK/DND reply with `%s` or `%%` shows as typed; Battle.net broadcasts
  stay on one line.
- The loot ticker shows currency icons (was always the question mark).
- The Notes item tab names an item that wasn't cached yet once it loads.
- Options panel: "Add binding" works while in combat; "Set" with an empty
  CVar value does nothing.
- Main bar: the page arrows (left of the main bar) no longer react to clicks;
  Edit Mode's "hide bar scrolling" is now set in our layout.
- Combo points follow the target: switching targets shows that target's
  points (WoW Forever keeps them on the target).
- The objective tracker is made invisible at login, but really hidden only
  after our Edit Mode layout is applied. Check `/console taintLog 1` shows no
  blocked action for the right-side action bars.
- With no tracked quests, toggling the tracker on (or `shownOnLogin`) shows
  no empty tracker frame; tracking a quest afterwards shows it as usual.
- Edit Mode: with five account layouts already, a chat line asks to delete
  one instead of saving a sixth. Our layout is saved only once Blizzard has
  the layouts (`EditModeManagerFrame:IsInitialized()` at entering the world).
- Chat: lines Blizzard keeps in the cinematic letterbox stay out of the chat;
  Guild Discord users' names aren't links; `{star}`/`{rt1}` show as raid icons
  where Blizzard shows them, and `{tags}` are sent language-independent.
  Our whispers no longer set Blizzard's "last told" target: the re-whisper
  key only offers whispers from Blizzard's own input box (and received ones).
- Flight list: a list taller than the map scrolls (Blizzard's scroll box with
  a minimal scroll bar that shows only when needed); free flights show no cost.
- Players: sessions open at logout end at the logout; after a `/reload` in the
  same group they continue, after a later login alone the rating popup shows.
- Settings: `GxApi` and the resolution CVars are no longer set from the
  profile; saved overrides of them are dropped at login.

### Loot ticker and roll cards (#72)
- Loot ticker: only your own loot; no lines for other players or rolls. Loot,
  currency and gold from a boss fight (chat lockdown) appear once the fight
  is over, not before and not twice.
- Blizzard's Need/Greed/Pass popup no longer opens; our card does (top
  center, below the notch). `/console taintLog 1` shows nothing blocked after
  rolling. Bind-on-pickup items still ask for confirmation (Blizzard's
  dialog); the card stays open until you click Okay there and shrinks then;
  after Cancel it stays open and you can choose again (#112). With a roll
  open, `/reload` or zone (loading screen): only our card shows, not
  Blizzard's popup next to it (#111). A roll you haven't answered yet can
  still be rolled on after the `/reload` or loading screen: its card is open
  with the time left, not a dimmed "passed" card or no card at all (#115).
- Need/Greed/Transmog/Pass on the card really roll; greyed-out buttons show
  the reason on hover. Transmog replaces Greed for items that allow it.
- The answered card fills in the rolls and winner; it matches the right
  drop when the boss drops two of the same item.
- Not answering: the card turns into a dimmed "passed" card when the timer
  runs out.
- Count badges (#106): while a roll is open, the badges on Need, Greed and
  Pass count up as the others choose. Unverified whether the loot history
  shows the others' choices before the roll is decided; without that the
  badges stay empty until you choose. `/sui rolls` shows 1 · 2 · 1 on the
  open card; `/sui roll` counts up within a few seconds.
- Hovering the notch while cards are open (#84): the island stays down and
  the cards stay put, also for `/sui roll` cards; it comes up again once the
  last card has faded. With the island already open when a roll starts, the
  cards slide below it and back up when it closes.
- Which parts of `GetLootRollItemInfo` are secret during a fight (the card
  then shows what it can, buttons still work), and whether trash rolls
  appear in the loot history at all (without it the answered card shows no
  winner and fades after `resultTimeout`).
- History: entries survive a relog, aren't doubled after a `/reload`,
  group under the right boss and instance, and drops decided during a fight
  are added once it is over. Search, "Mine" and Clear work (after Clear and
  a `/reload` the session's drops don't come back, and the players window's
  roll counts don't go up, #113); Esc closes it;
  the loot ticker comes back when it closes.
- `replaceBlizzardRolls = false` + `/reload`: Blizzard's popup is back and
  our card appears after rolling there, with your choice (not "Pass" first,
  #114).
- `/sui roll 3` (#82): three cards with different bag items; the made-up
  players' choices show up within a few seconds, a click on Need/Greed/Pass
  shrinks the card (no real roll, no error), and the numbers and the winner
  appear once everyone chose; not answering passes after 30 s. The cards
  fade like real ones. `/sui roll history` lists the drops under
  "Simulated drops"; closing it brings the real history back, and nothing
  of it is in the saved history after a `/reload`.

### Players window (#86)
- First login after the update: the doubled players ("First-Last" and
  "First Last") are one entry with all sessions, rolls, wins and the note;
  `StevioUIPlayers.version` is 2. Old wins show their choice where the roll
  history still had the drop.
- Name spellings: a group member, the same player in the loot history and
  "Player info" from the chat name menu all open the same entry. This rests on
  the roster giving "First-Last" and chat "First Last-Realm" on WoW Forever
  (worked out from #42 and the doubled entries, not seen directly). If
  `GetNormalizedRealmName()` differs from the realm in chat names, chat lookups
  make a third spelling.
- Whisper opens the chat's whisper channel with "First Last" (the next Enter
  writes there, it doesn't open the input box); with the chat module off it
  prints "Press Enter and write /w First Last". Invite invites them.
- Window with an empty database and with a big one (200+ players): scrolling
  the list stays smooth, search and chips update, the sections and times are
  right, the selected row has the tint and the accent stripe, up/down and
  typing work, Escape closes, movement keys work again once it is closed and
  in combat. The window is moved by its title bar and is back there after a
  `/reload`; the gear opens the Players options page.
- Fonts: `‹›`, `„“`, `–`, `…` and `×` render (the standard font may lack one).
- Circles (initials, dots) are round (`Interface\Masks\CircleMaskScalable`),
  the star icon is readable at 10 px.
- Overview in 7 days, 30 days and everything; the columns' tooltips; names
  open the player; "Rate now" walks through the unrated groups of the week
  and "Later" moves on.
- Player page: verdict switch, tags (add, suggestions, remove), note editing
  (the date updates, more lines push the history down), history filters,
  role chip, stars, comments, item tooltips and shift-click linking, partners.
  Long boss lists wrap.
- Tooltip line with verdict and tags; the red chat line when an avoided
  player joins; the verdict switch in the popup after a group.
- `/sui players reset` and "Empty the database …" in the gear's menu: the
  dialog (with the warning icon) names the number of players; Yes empties the
  list and goes to the overview, No keeps everything. After a `/reload` the
  database is still empty.

Left out or simplified:
- Tag suggestions are only tags used before; there is no built-in list.
- THIS WEEK and THIS MONTH are the last 7 and 30 days, not calendar weeks.
- The window keeps its configured size; there is no resize grip.
- Suggestion chips are drawn with a plain border, not a dashed one.

### New design (#76, themes Dusk and Night violet)
Go through each with `style.theme = "dusk"` and once more with `"violet"`
(`/reload` after switching).
- Fonts: the chat header's `›`, the date line's `——` and the money squares
  render (the standard font may lack a glyph; then it shows as a box).
- Unit frames: shade and tinted missing health visible, text readable; no Lua
  errors (`/sui errors`) with a hostile player targeted outside the group in
  combat (secret health and class colors on the bar and its background).
- Cast bar in the accent; not interruptible stays grey.
- Action buttons: hover edge, pushed, checked (accent tint and edge, also on
  the active stance), cooldown, red keybinding out of range, empty slots only
  a hint. The keybinding keeps Blizzard's grey instead of `textMuted`, so the
  range tint keeps working.
- Set switcher: the dots follow the set.
- `/sui test 5`, `20`, `40`: name, role, debuffs and HoTs don't overlap; dead,
  out of range, aggro (inner edge) and target (2 px outside) look right.
  Damage dealers show no role icon (Blizzard's role delegate is handed an
  empty texture for them).
- Real group in combat: dispellable debuffs with a blue edge on the right,
  other debuffs continue to their left (the second aura container is anchored
  to the first, which sizes itself to its icons; check it closes up when there
  is no dispellable debuff). At most 2 dispellable + 1 other show. No taint.
  Not built: an extra blue inner edge on the cell while a dispellable debuff is
  up, as that can't be read safely in combat; the icon edge has to do.
- Keyboard healing cursor still visible with and without a target (its
  colors are unchanged, violet).
- Chat: headings and zone groups, pills, `✕` only on hover (also while the
  cursor moves onto the `✕`), accent marker, scrolling with many channels,
  date line; headings and channels evenly spaced; no light line inside the
  chat's or the mark bar's black border.
- Chat headings (#78): a click on "Log", "General" or "Channels" shows all lines
  of its channels by time with their tag, marks the heading like a row, reads
  their unread counts, takes new lines live (date line included) and keeps the
  input on "Only /commands here"; a click on a zone tag opens that channel;
  "Copy" copies the merged lines; a `/sui` reply while "Log" is open stays there.
- Chat fixes (#79): a long message (several wrapped lines, also with item
  links) shows in full as a preview while the chat is hidden; several long
  ones stay within the chat's area, the oldest dropping out; a click and the
  hover hold still work on each wrapped line. Text in the input line
  (Ä, g, y, item links) isn't cut off at the box's top or bottom edge.
- Chat input overlap (#88): with the chat open and nothing typed, no empty
  Blizzard input bar shows under it; Enter (and a slash command handed over)
  shows Blizzard's input box there, sending or Escape hides it again; the
  last message line (g, y, item links, raid icons) keeps clear of the input
  line's border.
- Chat last line (#89): the descenders of the newest message line (g, y in
  "Helga ... gn8"), its shadow and raid icons show in full instead of being
  cut off at the bottom, and still stop above the input line's border; the
  oldest line at the top is still cut off at the header line.
- Group cells in a real group (#80): class-colored health, name and power
  instead of plain white cells. If `/sui errors` lists an error from an aura
  container, the cells still paint; only that debuff or HoT group stays
  empty (the error points at the actual aura problem).
- Group cells in a real group (#81): class-colored health, name and power
  instead of black cells, also right after joining, after a `/reload` in the
  group and after someone leaves or joins. If they stay black, `/sui errors`
  should now list why (heal bars or an aura container failing to build).
- Notch island: round corners (stevio-ui/Media/Corner.tga), no shadow or light rim, grid with and
  without rested XP and reputation, many addon buttons muted until hovered,
  accent edge on the notes/players/rolls button while its window is open;
  also without a notch (fallback).
- Minimap: zone and time update; the tracking icon sits above the fade, the
  mail icon now at the lower right; `,` still hides the corner with the fade.
- Micro menu and bags: muted icons light up on hover and stay muted after
  Blizzard swaps a micro button's atlas; the panels sit behind both rows and
  hide with the corner. Micro buttons moved to the vehicle bar leave their
  (then empty) panel behind.
- Mark toolbar: panel with padding; the tooltip still sits above it.
- Tooltip: panel color and black border on every tooltip kind
  (`themedBackdrop` turns it off if it causes trouble).
- Different UI scales (0.64, 0.8, 1.0): 1 px edges stay sharp.

Left out on purpose:
- The buffs and debuffs at the top right (Blizzard's aura buttons) are
  unchanged: restyling them from addon code risks taint while auras are secret.
- The Inter font (optional in the spec) is not bundled; the standard font stays.
- No free bag slot count next to the bags (`showFreeSlots`, optional).
- The mana color stays Blizzard's.

### Fast loot (#90)
- With auto loot on, a corpse with several items is emptied at once and the
  loot window doesn't flash; holding the auto loot key (or auto loot off)
  shows the normal loot window, nothing is taken.
- Full bags, a bind-on-pickup confirmation or locked master loot: the window
  appears after `revealDelay` with what is left.
- The hidden window stays invisible (Blizzard's open fade is stopped, its
  close fade starts at alpha 0) and its item rows and close button don't
  catch clicks until it appears; the scroll bar (only with more rows than
  fit) is not covered. After it closes, the next loot window opens normally.
- Two corpses looted quickly one after the other (well within `revealDelay`)
  are both emptied at once.
- Fishing, mining, herbalism and skinning loot the same way.

### Unit frame tooltips (#91)
- Hovering player, target, focus, pet, target of target and a group grid cell
  shows the unit's tooltip above the minimap; it hides on leaving and follows
  health changes while hovered. Left/right click still target and open the menu.
- Group cells after a roster change (someone joins, leaves or moves group) show
  the new unit, also in combat; an empty cell shows nothing.
- With `unitFrames` off no tooltip appears; no taint errors (`/sui errors`).

### Settings window (#92)
The pure parts (metadata, search, key conflicts, raid mirroring, deviations,
sharing) are unit tested, and `tests/settings_window_test.lua` renders every
page with faked frames. Nothing of the window has been seen in the game yet.

- Opens with `/sui config`, `/sui`, the gear in the notch island and the button
  in Options → AddOns → stevio-ui; moves, resizes, remembers both after a
  reload; Escape closes it (and first empties the search). In German and
  English.
- Every module page opens without errors (`/sui errors`); sliders (round
  thumb, accent fill, number box, mouse wheel, arrow keys in the box),
  switches, steppers, segmented choices, dropdowns, colour swatches (Blizzard's
  colour picker in front of the window), lists and positions change their
  value; the dot, "Default: x" and "Reset" appear and go again; the reload
  bar counts the changes and "Reload now" reloads.
- Static popups (reset module, restore, reset everything) and menus appear in
  front of the window, not behind it.
- Group grid page: the four preview cells look like the real ones and follow
  changes (name size, colours, out-of-range opacity). Each change of the group
  config builds four new cells and keeps the old ones hidden (a few frames per
  change, gone after a reload). The test buttons run `/sui test 5|10|25|40`.
- Search "abstand": gaps of unit frames, notch, group grid, chat and loot;
  chips filter by module; values change in the result rows.
- Keybindings: "+" then Shift+A on an action shows the conflict with
  "Strafe left" in orange; Escape cancels; the arrow keys are refused while
  keyboard healing is on; Reset brings the profile's keys back; changes in
  Blizzard's keybinding menu show up as own. Only keyboard keys can be
  captured (no mouse buttons). Binding in combat waits for its end.
- Graphics & game: change the view distance and go back to the profile; the
  values the controls show fit the client (levels are named "Level n", CVars
  without a known range get a text box). With "Same values in raids" on, the
  `RAID…` CVars follow their base at login without a change message on every
  login; switched off, they show in their own group.
- Profile & backup: agreement and last application times (older states say
  "unknown"), the backup date (only for backups taken from now on), the
  deviations list with resets, export with and without keys/game settings,
  "Copy" selects the text (Cmd+C on the Mac), import on a second character
  (preview, skipped entries, "Take over" then reload), restore asks first.
- Open the window in combat: no taint messages; key capture and binding
  changes wait for the combat to end.

Simpler than the design, on purpose:
- The search highlights the term in accent colour instead of a tinted pill.
- The keybindings page lists own bindings in their Blizzard category (the
  "Own" chip filters them) instead of a separate "Own" group, and draws at
  most 150 actions (the search finds the rest of "Not bound").
- "What is set?" opens the keybindings or graphics page with all entries, not
  filtered to the profile alone.
- "Later" hides the reload bar until the next change instead of keeping it.
- "What's new" on the start page is left out: there is no CHANGELOG.
- Only `settings.mirrorRaidCVars` is marked `live`; whether other values
  already take effect without a reload wasn't checked, so they all wait for one.

### News band and mailbox (#98)
- Sell something at the auction house, then walk away: "Sold: <item>" runs
  through the band below the notch, also far from the auction house. Sold
  during a boss fight, it shows once the fight is over.
- The band hides while the notch island is open or roll cards show, and comes
  back afterwards with the same items (the 60 seconds don't run meanwhile).
- `/sui news`: the text enters at the right edge, runs left without gaps and
  goes on seamlessly when a short line runs around.
- The mailbox's gold line sits at the top right of the inbox without covering
  Blizzard's title or buttons, updates when you take gold, and is gone on the
  send tab.

### News band config (#99)
- With `/sui news` running, changing the sold-auction duration, width, font
  size, speed or separator in the settings window changes the band at once,
  without the reload prompt (new items get the new duration; ones already
  running keep theirs).
- The news test mode (`/sui news test`, `testInterval`) was removed in #112;
  a saved `testInterval` is dropped at login.

### Wardrobe (#103)
Written without a client to test in; everything below needs a check.
- Open the bags: the mannequin sits left of them, with a `+` tab. `+` asks
  for a name and creates a set holding what you wear. Open the bank: the
  mannequin moves beside the bank and shows "Fetch from bank" and "Store
  other sets".
- The slots match the client: no shirt and tabard; check whether a ranged or
  relic slot exists for a paladin in WoW Forever and shows up then.
- Drag a ring from the bags onto the head slot: it lands in a free ring slot.
  Drag it onto a ring slot: it goes there and leaves the other ring slot of
  that set. Drag a bank item onto a slot: it gets the `B`. Nothing is equipped
  by any of this, and the item goes back to where it was (the cursor is empty).
  If dragging does nothing, C_Cursor.GetCursorItem and the remembered pickup
  both failed to tell where the item came from.
- A dual-wielding class can put a one-hander into the off hand, a paladin
  can't. An item you can't wear is refused (C_PlayerInfo.CanUseItem).
- "Put on": all items in the bags and swapped rings/trinkets end up in their
  slots, the chat says "Put on Heal." (or lists what is in the bank or
  missing). Blizzard's equipment manager then has a set "Heal" with exactly
  those slots. Rename and Delete change that Blizzard set too.
- Not yet bound items (#104): add a bind-on-equip item and another unbound
  one to a set and click "Put on". The other items go on first, then the
  game's "will bind it to you" dialog stays open and the swap waits. Okay:
  the item goes on and the next unbound one asks. Cancel: the rest goes on
  and the chat says "not bound, so not put on: Head". If the dialog flashes
  and vanishes, C_Item.IsBound or the EQUIP_BIND dialog names differ in this
  client.
- The keybinding "Wardrobe: put on next set" switches between two sets, also
  when one of them has an item in the bank or missing (#125).
- An item the game refuses without a dialog (e.g. too low a level): "Put
  on" gives up after a few tries and says "not everything could be put on",
  instead of trying every 0.3 s (#124).
- From a set with one-hander and off hand to a set with a two-hander (or a
  bow or gun) and no off hand (#113): the off hand goes into the bags first,
  then the two-hander replaces the one-hander, so both slots of the old set
  end up empty of its items. A wand keeps the off hand. With the bags full,
  the chat adds "no room in the bags for: Off Hand" and nothing in the hands
  changes. A set holding a two-hander and an off hand (Titan's Grip) keeps
  the off hand.
- In the bags, set items show a dim cover with the initials ("HT" for an item
  in Heal and Tank); hovering shows the item and its tooltip line
  "Wardrobe: Heal, Tank". Also in the bank tabs and the warband bank.
- At a merchant: right-click and drag on a set item do nothing but print "…
  is not sold"; other items sell as usual. "Sell all junk" is unaffected.
- Mailbox, trade, auction house, scrapping machine and the disenchant cursor:
  covers get a red edge and red initials, the tooltip says "careful, keep
  it!". Deleting a set item prints a red warning before the confirmation.
- Sell or mail a set item away (with the protection off): its slot gets the
  red edge and "Missing" in the tooltip.
- Using a potion from the bags during combat still works (the covers must
  not taint the bag buttons).

### Layout follows the sizes (#1, #30, #61, #179, #180, #184, review 112)
- At the shipped sizes the bottom cluster is where it was. The top right
  changed on purpose: the buff icons end at the same right edge as the debuff
  icons (12 units further right), the debuffs start 6 units lower (below the
  second buff row's timers) and the right edge bars and the tracker 20 units
  lower (below the second debuff row). With 9+ debuffs the second row no
  longer touches the bars' top buttons.
- Change `auras.buffs.iconsPerRow` to 8, `reload`: the debuffs, bars and
  tracker move below four buff rows. Change `actionBars.iconSize` to 100 %:
  the three bar rows don't overlap, the unit frames, set button and group
  grid sit beside and above the wider block. A position moved in the
  settings window stays where it was put.
- The aura frames' Edit Mode padding is written as 5. Check Edit Mode shows
  it so.
- `/console externalDefensivesEnabled 1`, `/reload`: Blizzard's external
  defensives frame (`/dump ExternalDefensivesFrame`) sits right below the
  debuffs, filling from the right, and the bars and tracker below it.
  Unverified whether this client loads and shows it at all.
- Toggle External Defensives in Blizzard's options (or `/console
  externalDefensivesEnabled 0` and `1`) without `/reload`, also in combat:
  the bars and tracker move below the frame or back up at once (after
  combat), without overlapping it or leaving a gap.
- Edit Mode with all 5 account layouts taken: the "already has 5 account
  layouts" notice shows once per session, not again on a spec change or UI
  scale change.
- Saved values from before review 112 whose whole action bar list has
  Bar4/Bar5 at y -152: after updating they sit below the debuffs, not 20
  units over the second debuff row. (Imported exports don't run the
  migrations, so an old export still brings -152 back.)

### Target auras and the minimap corner (review 112)
- Hover a target buff and an own debuff on the target, also in combat:
  Blizzard's aura tooltip shows.
- Change the UI scale (or resize the window) without `/reload`: the map,
  the mark toolbar, the default tooltip position and the vehicle leave
  button follow after a moment (after combat if in combat; the Edit Mode
  layout is saved again, so the UI re-lays itself out once).
- In combat, press the corner key: the mark toolbar disappears for real (a
  click where it was does not mark the target), and comes back with the key.
  Rebind the corner key in the keybindings: the new key works.
- `/dump QueueStatusButton:GetScale()` after login and after changing the
  Group Finder size in Edit Mode: 0.8.
- The clock on the map and in the notch follows Blizzard's clock options
  (12/24 hours, local/server time) and changes with the minute.

### Review fixes (#112)
- Group finder on a German client: tick an activity group in the activity
  dropdown; the list shows groups of every language without pressing the
  search button, and no "blocked action" message appears.
- Mailbox: hovering the gold line shows a hint; clicking it takes the gold
  out of every letter (also those with items, which stay), skips cash on
  delivery letters, and stops by itself. The line counts down and
  disappears. Closing the mailbox mid-run stops it. Turning inbox pages
  updates the line.
- Flight list: hovering a destination highlights its node on Blizzard's
  flight map (route lines, the node's tooltip), on both the newer flight map
  and the old taxi map; leaving the row or closing the map clears it. No
  Lua error or taint message when flying afterwards.
- Loot ticker: looting the same item again while its line shows only updates
  the count; the line doesn't blink out and fade in again.
- Mark toolbar: the symbol tooltips use the client's own names (German
  client: Blizzard's German wording, which may differ slightly from before).

### Bag buttons in the notch (#121)
Written without a client to test in.
- Open the island: below the micro menu the backpack and bag slots sit in a
  row, centered, shrunk where the island is too narrow. Closed, they are
  invisible and can't be clicked.
- Clicking opens the bags; dragging a bag onto a slot equips it; the free
  slot count on the backpack updates. Equipping or removing a bag relays the
  row out without a gap.
- Where the bag bar used to be nothing is drawn and nothing takes clicks. In
  Edit Mode the bar can still be selected there (invisible) and changing its
  orientation, size or padding changes the row in the island.
- Bar 1, the micro menu and the loot ticker (still above the invisible bar)
  stay where they were; no Lua error after `/reload`, entering and leaving a
  vehicle or opening and closing Edit Mode.

### Cooldown Manager taint (#125)
Written without a client to test in. The layout part no longer applies its
Edit Mode layout itself; it saves it and asks for a reload.
- First login after updating: the window "The stevio-ui Edit Mode layout
  changed ..." may show once (the layout config changed). "Reload now"
  reloads; afterwards the column is in place and `/sui layout` says it is
  active. "Later" closes the window; `/sui layout` then says it applies after
  `/reload`.
- After that reload: fights with the Cooldown Manager (Essential, Utility,
  tracked buffs) show no error tainted by `stevio-ui-layout`
  (CooldownViewer.lua:984 'startTime', CooldownViewerItemData.lua:837
  'hasTotem', GetUnitAuras(), CooldownViewer.lua:1691/1700/1873).
- Equip or remove a ranged weapon or off hand, summon or dismiss a pet:
  the window asks for a reload; after it the column fits again. Nothing
  moves before the reload.
- Switch the talent group with a profile picked for the new group: the
  Cooldown Manager switches and the window asks for a reload; after it the
  picked profile is active and the window doesn't come back.
- Check that the layout saved without activating is the active one after the
  reload (`C_EditMode.SaveLayouts` with `activeLayout`, and
  `C_EditMode.OnLayoutAdded(index, false, false)` for a new one), also on a
  character without the layout yet. If it isn't, the writer has to activate
  it another way.
