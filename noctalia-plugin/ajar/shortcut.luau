--!nonstrict
-- The tile in the control center.

local status = require("./status.luau")

local function show()
    local st = status.current()
    shortcut.setLabel(noctalia.tr("tile"))
    shortcut.setIcon("door-enter", "door")
    shortcut.setActive(status.isOpen(st))
    shortcut.setEnabled(st.state ~= "unavailable")
end

function onClick()
    status.toggle(status.current())
end

function onRightClick()
    noctalia.togglePanel("techbysakh963/ajar:menu")
end

show()
noctalia.state.watch("status", show)
