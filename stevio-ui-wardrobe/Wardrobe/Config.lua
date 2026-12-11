local ns = StevioUI

ns.config.wardrobe = {
	enabled = true,

	-- The mannequin beside the bags and the bank.
	slotSize = 36,
	-- Space for the set's name, state and buttons between the slot columns.
	middleWidth = 150,

	-- Set items in the bags and bank show only a dim marker (the initials of
	-- their sets) instead of the item; hovering shows the item.
	coverSetItems = true,
	coverAlpha = 0.85,
	markerSize = 13,

	-- A click on a set item at a merchant does nothing instead of selling it.
	blockSelling = true,
	-- Set items are marked red, with a warning in their tooltip, while the
	-- mailbox, trade, auction house or a spell aimed at an item (disenchant)
	-- could take them; deleting one warns in the chat.
	warnings = true,
}
