--!nonstrict
-- The menu behind a right click on the door: turn on or off, with or without a reminder.

local status = require("./status.luau")
local tr = noctalia.tr

local REMINDERS = { "15m", "30m", "1h" }

local function choice(key, glyph, variant, ...)
    local words = { ... }
    return ui.button({
        key = key,
        text = tr("menu." .. key),
        glyph = glyph,
        variant = variant,
        contentAlign = "start",
        onClick = function()
            status.send(table.unpack(words))
            panel.close()
        end,
    })
end

local function render()
    local st = status.current()
    local open = status.isOpen(st)
    local rows = {
        ui.row({ key = "title", gap = 10, align = "center" }, {
            ui.glyph({
                name = status.glyph(st),
                size = 22,
                color = if open then status.AMBER else "on_surface",
            }),
            ui.label({ text = status.title(st), fontWeight = "bold", flexGrow = 1, maxLines = 2 }),
        }),
        ui.label({ key = "hint", text = tr("hint." .. st.state), color = "on_surface_variant", maxLines = 3 }),
    }

    if st.state == "off" or st.state == "stale" then
        table.insert(rows, choice("on", "door-enter", "primary", "on", "--notify"))
        for _, time in REMINDERS do
            table.insert(rows, choice("on_" .. time, "bell", "ghost", "on", "--notify", "--remind", time))
        end
    elseif open then
        table.insert(rows, choice("off", "door", "primary", "off", "--notify"))
        if st.state == "on" then -- reminders are only for Ajar's own rule
            for _, time in REMINDERS do
                table.insert(rows, choice("remind_" .. time, "bell", "ghost", "remind", time))
            end
            if st.remindAt then
                table.insert(rows, choice("remind_cancel", "bell-off", "ghost", "remind", "cancel"))
            end
        end
    end
    panel.render(ui.column({ gap = 6, padding = 14 }, rows))
end

function onOpen()
    render()
end

noctalia.state.watch("status", render)
