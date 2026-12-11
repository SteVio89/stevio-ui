local addonName, ns = ...

-- The single global: the parts (stevio-ui-chat, ...) share this namespace
-- (`local ns = StevioUI`), and their Bindings.xml and /dump reach it here.
StevioUI = ns

ns.config = {}

-- Texts come in German and English, picked by the client language.
ns.isGerman = GetLocale() == "deDE"

function ns.T(english, german)
	return ns.isGerman and german or english
end

local modules = {}
local modulesByName = {}

function ns.RegisterModule(name, module)
	module.name = name
	modules[#modules + 1] = module
	modulesByName[name] = module
	return module
end

local dispatcher = CreateFrame("Frame")
local handlers = {}

-- Each handler runs protected, so one error doesn't skip the others.
dispatcher:SetScript("OnEvent", function(_, event, ...)
	for _, handler in ipairs(handlers[event]) do
		ns.SafeCall(handler, event, ...)
	end
end)

-- Both register and unregister copy the handler list instead of changing it:
-- the dispatcher keeps iterating over the old list, so a handler added or
-- removed during dispatch takes effect from the next event on.
function ns.RegisterEvent(event, handler)
	local registered = handlers[event]
	if not registered then
		registered = {}
		dispatcher:RegisterEvent(event)
	end
	local list = {}
	for i, existing in ipairs(registered) do
		list[i] = existing
	end
	list[#list + 1] = handler
	handlers[event] = list
end

function ns.UnregisterEvent(event, handler)
	local remaining = {}
	for _, registered in ipairs(handlers[event] or {}) do
		if registered ~= handler then
			remaining[#remaining + 1] = registered
		end
	end
	if #remaining > 0 then
		handlers[event] = remaining
	elseif handlers[event] then
		handlers[event] = nil
		dispatcher:UnregisterEvent(event)
	end
end

-- Runs `fn` whenever the addon restrictions (and with them the chat lockdown)
-- may have changed: their event, and the end of combat. A frame later,
-- because IsAddOnRestrictionActive only reports the new state once the event
-- is through (RestrictedActionsDocumentation).
function ns.OnRestrictionsChanged(fn)
	local function Soon()
		C_Timer.After(0, fn)
	end
	ns.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", Soon)
	ns.RegisterEvent("PLAYER_REGEN_ENABLED", Soon)
end

-- Runs `fn`, reporting an error to the error handler instead of raising it.
-- xpcall calls the handler before the stack unwinds, so the error log and
-- BugSack show the failing code's stack and locals (Blizzard's own pattern,
-- Blizzard_SharedXMLBase/ErrorUtil.lua), not SafeCall's.
function ns.SafeCall(fn, ...)
	return xpcall(fn, CallErrorHandler, ...)
end

-- Addon output: "stevio-ui: text", or a further line without the prefix.
-- `ns.printing` marks it as ours while it runs through print(), so the chat
-- can open on it (an answer to something just typed) but not on other addons' output.
local function PrintMarked(line)
	ns.printing = true
	local ok, err = pcall(print, line)
	ns.printing = false
	if not ok then
		error(err, 0)
	end
end

function ns.Print(text)
	PrintMarked(("|cff33ff99%s|r: %s"):format(addonName, text))
end

function ns.PrintLine(text)
	PrintMarked(text)
end

-- Like ns.Print, but for a notice nobody asked for (e.g. at login): it only
-- counts as unread in the System channel instead of opening the chat on it.
function ns.Notify(text)
	print(("|cff33ff99%s|r: %s"):format(addonName, text))
end

local slashCommands = {}

function ns.RegisterSlashCommand(name, handler)
	slashCommands[name] = handler
end

-- What follows /sui: " Name some args " -> "name", "some args".
function ns.ParseSlash(input)
	local name, rest = input:match("^%s*(%S*)%s*(.-)%s*$")
	return name:lower(), rest
end

-- A /sui command of module `moduleName`: always listed, but it only runs
-- once the module is enabled (and its OnEnable succeeded); before that it
-- says the module is off.
function ns.RegisterModuleCommand(name, moduleName, handler)
	ns.RegisterSlashCommand(name, function(input)
		local module = modulesByName[moduleName]
		if module and module.active then
			handler(input)
			return
		end
		ns.Print(ns.T("%s is turned off", "%s ist ausgeschaltet"):format(moduleName))
	end)
end

SLASH_STEVIOUI1 = "/sui"
SlashCmdList.STEVIOUI = function(input)
	local name, rest = ns.ParseSlash(input)
	local handler = slashCommands[name]
	if handler then
		handler(rest)
	else
		local names = {}
		for commandName in pairs(slashCommands) do
			-- "" is /sui alone.
			if commandName ~= "" then
				names[#names + 1] = commandName
			end
		end
		table.sort(names)
		ns.Print("/sui " .. table.concat(names, " | "))
	end
end

-- Saved data the core kept for a part until the split (#120), in the saved
-- variable `old`, moves to the part's own variable `new` once: from then on
-- the core saves nothing in its place. Returns the part's table ({} for a
-- new character). A part's saved variables are loaded at login, as are the
-- core's, so this runs from OnEnable.
function ns.TakeOverSaved(new, old)
	local saved = _G[new] or _G[old] or {}
	_G[new] = saved
	_G[old] = nil
	return saved
end

local combatQueue = {}

-- Protected frames can't be moved, reparented or rebound during combat lockdown,
-- so such changes wait for the lockdown to end instead of erroring. A function
-- queued again only runs once, at its latest position: every caller passes one
-- that brings things up to date, so the outcome is the same as running each.
function ns.RunAfterCombat(fn)
	if not InCombatLockdown() then
		fn()
		return
	end
	for i, queued in ipairs(combatQueue) do
		if queued == fn then
			table.remove(combatQueue, i)
			break
		end
	end
	combatQueue[#combatQueue + 1] = fn
end

-- Each queued function runs protected: one that fails doesn't drop the
-- others, which were already taken out of the queue.
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
	local pending = combatQueue
	combatQueue = {}
	for _, fn in ipairs(pending) do
		ns.SafeCall(fn)
	end
end)

-- Each module enables protected: one failing module doesn't keep the later
-- ones from loading.
local function EnableModules()
	for _, module in ipairs(modules) do
		local config = ns.config[module.name]
		if not config or config.enabled ~= false then
			module.active = ns.SafeCall(module.OnEnable, module)
		end
	end
end

-- A /reload during combat starts the addon under lockdown, where secure frames
-- can't be configured; building everything afterwards avoids half-set-up frames.
ns.RegisterEvent("PLAYER_LOGIN", function()
	StevioUIState = StevioUIState or {}
	-- Left from the takeover of game settings (until #117): the consent, the
	-- backup of the settings from before it and the profile's timestamp.
	StevioUIState.consented, StevioUIState.consentTime = nil, nil
	StevioUIState.backup, StevioUIState.lastApplied = nil, nil
	ns.RunAfterCombat(EnableModules)
end)
