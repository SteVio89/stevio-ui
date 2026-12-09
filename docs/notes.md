# Notes (#44)

A notes window for item notes and general notes, opened with `/sui notes`
(its notch button was removed in #87). All notes are account-wide (`StevioUINotes`).
Notes on players moved to the player database in #74, see `docs/players.md`.

## Items

Free text per item type (item ID), nothing automatic. Alt+right-click an item
(bags, bank, chat links) to edit; Save, or Remove (saving empty text removes it
too). Shown as a line in the item tooltip. The Items tab lists all item notes;
dropping an item on it adds one.

## Window

The window can be dragged and opens where it was left (`StevioUINotes.window`,
#159). Items dropped on the Items list are taken while an item is on the
cursor (`CURSOR_CHANGED`, only watched while the window is open).

## General notes

A plain list of free texts; the first line is the title.

## Check in game

- Alt+right-click on bag and bank items opens the item note box and does not
  use the item.
- The note line appears in item tooltips.
- Dragging an item from the bags onto the Items list adds it; clicking rows
  works while no item is held.
- The window opens where it was dragged to, also after a /reload.
