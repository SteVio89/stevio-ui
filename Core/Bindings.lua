local _, ns = ...

-- Names shown in Blizzard's keybinding menu for the bindings in Bindings.xml.
local T = ns.T

BINDING_HEADER_STEVIOUI = "stevio-ui"
BINDING_NAME_STEVIOUI_TOGGLE_TRACKER = T("Toggle objective tracker", "Questverfolgung ein-/ausblenden")
BINDING_NAME_STEVIOUI_TOGGLE_CORNER = T("Toggle minimap corner", "Minimap-Ecke ein-/ausblenden")
BINDING_NAME_STEVIOUI_TOGGLE_CHAT = T("Toggle chat", "Chat ein-/ausblenden")
-- Only shows the chat: addon code never opens Blizzard's input box (see the chat's Input.lua).
BINDING_NAME_STEVIOUI_CHAT_INPUT = T("Chat: show (Enter writes)", "Chat: zeigen (Enter schreibt)")
BINDING_NAME_STEVIOUI_CHAT_NEXT = T("Chat: next channel", "Chat: nächster Kanal")
BINDING_NAME_STEVIOUI_CHAT_PREVIOUS = T("Chat: previous channel", "Chat: voriger Kanal")
BINDING_NAME_STEVIOUI_ACTIONSET_NEXT = T("Next action set", "Nächstes Aktionsleisten-Set")
BINDING_NAME_STEVIOUI_WARDROBE_NEXT = T("Wardrobe: put on next set", "Garderobe: nächstes Set anlegen")
