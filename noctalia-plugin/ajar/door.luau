--!nonstrict
-- The door in the bar: quiet when sudo asks for a password, amber when it does not.

local status = require("./status.luau")

local function show()
    local st = status.current()
    barWidget.setGlyph(status.glyph(st))
    barWidget.setGlyphColor(
        if status.isOpen(st) then status.AMBER
        elseif st.state == "unavailable" then "on_surface_variant"
        else "on_surface"
    )
    barWidget.setTooltip(status.title(st) .. "\n" .. noctalia.tr("door.tip"))
end

function onClick()
    status.toggle(status.current())
end

function onRightClick()
    noctalia.togglePanel("techbysakh963/ajar:menu")
end

show()
noctalia.state.watch("status", show)
