# stevio-ui-layout: design (#122)

The player likes Blizzard's Edit Mode, but it feels random: elements grow
sometimes in both directions, sometimes in one, and snapping depends on how
the frame was dropped. And the Cooldown Manager profile should follow the
talent group. This part writes the Edit Mode layout from code, so it is the
same every time and works for (nearly) every class.

## Why Edit Mode feels random (findings, Blizzard source)

- No element has a grow-direction setting. A frame grows from its saved
  anchor point, and Edit Mode never lets you pick that point:
  - dropped without a snap: the engine picks the nearest screen region;
  - snapped: magnetism's choice; a double snap (screen edge on both axes)
    keeps only the second, e.g. the top-left corner is saved as `TOP`, so
    the frame grows to both sides;
  - one arrow-key nudge re-anchors to `TOPLEFT`;
  - party/raid always save as `TOPLEFT`, boss frames as `TOPRIGHT`.
- Snapping: only on drag release, 8 px, only to highlighted frames, the
  nearest target wins.
- Cooldown Manager viewers: one slot per *tracked* spell (minimum 2); hidden
  ("hide when inactive") icons keep their slot. The box resizes around its
  anchor (default `BOTTOM`, centred). Its size changes only when the tracked
  list, orientation, icon limit, size or padding changes.
- Buff/debuff frames: a box sized for the maximum icon count; icons fill
  from one corner.
- Forever has one specialization per class; "dual spec" is two spec groups.
  Blizzard switches Cooldown Manager layouts per specialization only, so it
  never switches between the groups.

## Decisions (with the player, 2026-12-11)

1. A new part, **stevio-ui-layout**: turning it off in the addon list gives
   Blizzard's Edit Mode back as it was.
2. It writes a **character layout named "stevio-ui"** on each character, at
   every login, and saves it as the active layout (applied by Blizzard at
   the next reload, see "Taint" below). **The code always wins**:
   changes made in Edit Mode to this layout are overwritten at the next
   write. The player's own layouts are never changed.
3. **Everything** (every Edit Mode element) gets its place from the code
   config.
4. Positions are **computed from screen anchors** (bottom centre, corners),
   never chained to other elements: an element anchored to another that has
   no size yet at login can end up 1x1 (Blizzard's bug seen in #118). The
   module computes the offsets at login from known sizes (icon size, tracked
   spell count, class power or not).
5. **Rule for elements that change size** (Cooldown Manager bars, the
   Personal Resource Display with or without class power, buffs): there is a
   fixed spine at the bottom; every changing element grows away from it,
   never into another element; the most changing one sits at the outer end.
   No hook on Blizzard's viewers (their gaps stay): the layout is built
   around Blizzard's behaviour instead of changing it.
6. **Start values are imported** from the player's current layout:
   `/sui layout dump` writes it to SavedVariables, the player puts
   `WTF/Account/<account>/SavedVariables/stevio-ui-layout.lua` into the
   repo's `debug-screens/`, and it becomes the code config. Only the centre
   cluster is then redone with the rules above.
7. **Recomputed** at login and whenever what it is measured from changes
   (out of combat, once the events are quiet for half a second): the
   Cooldown Manager bars (profile, talent group, tracked spells, level), the
   swing timers (weapons), stance and pet bar, the action bars switched on,
   the screen size. Written only when something moved.
8. **Cooldown Manager profile per talent group**: two dropdowns ("Primary",
   "Secondary") under Blizzard's Cooldown Manager window; the choice is saved
   per character. On a group switch (out of combat) the mapped profile is
   activated the way Blizzard's own dropdown does it, then a reload is
   asked for (see "Taint" below). Nothing is mapped: no switch.
9. A **backup** of all the player's Edit Mode layouts (export strings) is
   saved before the first write.
10. These writes are exceptions to #117's rule, allow-listed one by one in
    `tests/no_settings_writes_test.lua`: the Cooldown Manager profile switch
    (built), and later `C_EditMode.SaveLayouts`, `C_EditMode.OnLayoutAdded`
    (writer). `C_EditMode.SetActiveLayout` is no longer called (#125).

## Taint (#125)

Applying a layout (`C_EditMode.SetActiveLayout`) and switching a Cooldown
Manager profile (`CooldownViewerSettings:SetActiveLayoutByID`) run
Blizzard's own Lua. Called from an addon, that Lua runs tainted, and what it
writes into the Cooldown Manager bars stays tainted. From then on the bars'
event handlers run tainted and fail on secret values in combat ("attempt to
perform arithmetic on field 'startTime' (a secret number value, while
execution tainted by 'stevio-ui-layout')", "GetUnitAuras(): Auras cannot be
accessed when secret while tainted", ...), until the next reload. So:

- The layout writer only saves (`C_EditMode.SaveLayouts` with our layout as
  the active one, `C_EditMode.OnLayoutAdded` without activating). Blizzard
  applies it at the next reload or login, in its own untainted code. A
  change asks for that reload (Reload.lua: a chat line once per session and
  a small window with "Reload now").
- The profile switch has no data-only path, so it still switches, then asks
  for a reload. After it, Blizzard starts with the picked profile and no
  further switch is needed.

## The centre column (with the player, 2026-12-11)

The player's layout felt split and random: no shared centre line (Essential
sat 40 left of centre, the rest hung on its left edge, so every width change
moved it all sideways), everything leaning left, nothing mirrored, gaps of
2 to 5, action bars still in view although the player plays by keybinding.
Goal: as few elements as possible with as much information as possible,
eyes on the centre.

- One column on the screen's vertical centre line, lower third, one gap (4):
  resource display (its bottom edge is the spine; it and its class power
  grow up), swing timers as a thin line (8, no title or time), Essential,
  Utility, cast bar, tracked buff icons; all anchored by their top, centred.
- Resource display and swing line as wide as Essential (resource: 200 x
  size 70–150 % x width 50–150 %; swing: 213–852 x scale; cast bar only
  208 x 100–150 %).
- Player frame (only its portrait shows, #119) and target frame mirrored
  beside the column, their tops on the spine; buff bars under the target;
  external defensives as a row under the player frame and its pet frame
  (pet frame in Blizzard's default place under the player frame).
- Party and raid: a fixed place up left of the screen's middle, anchored to
  the top centre by their top left corner, party frames stacked vertically
  (placed by hand in Edit Mode and taken over into the config, 2026-12-12).
- Action bars: one block at the bottom centre, bar 1, stance + pet, bars
  2–8; all of them stay visible in combat too. The spine moves up
  when the block would reach the column.
- Hidden elements (a swing timer without the weapon, an empty Utility bar)
  take no room; the layout is rewritten when they show.
- The rest: the places of the player's layout "Test" (dump 2026-12-11),
  elements chained to others anchored to the screen where they were;
  buffs, debuffs and quest tracker 12 from the right edge.

## Build steps

Status: all steps built; the writer (steps 4 and 5) is not yet tested in
the game. After five dumps (Paladin both groups, Rogue) the player chose the
profile switch first, then the writer with the centre column above.
The dumps confirmed: Forever reports the talent group (`specialization` is 1
in both groups, so the switch keys on the group); changing the group alone
left the Cooldown Manager on the other group's profile; the active profile
id reads correctly. Essential bar widths seen: 98 (Rogue 1), 242
(Heal-Pala), 338 (Paladin group 1), 434 (group 2 on the wrong profile).

1. Spec (this file).
2. `/sui layout dump`: read-only export of the active layout, the live rect
   of every Edit Mode element, screen size, UI scale, class, talent group,
   class power, and the Cooldown Manager profiles and viewer sizes.
3. Cooldown Manager profile per talent group, with the dropdowns.
4. Layout writer: the "stevio-ui" character layout, backup, saved as active,
   rewrite whenever a measured size changes (Layout/Layout.lua,
   Layout/Systems.lua).
5. The config imported from the dump, and the computed centre column
   (Layout/Config.lua, Layout/Plan.lua).

## Open

- The centre-cluster arrangement: taken from the imported layout, then
  checked with the player.
- ~~Whether `C_SpecializationInfo.GetSpecialization()` differs per group~~:
  it doesn't (1 in both groups).
