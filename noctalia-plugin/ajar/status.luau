--!nonstrict
-- What each state of Ajar means, shared by the door, the tile and the menu.

local M = {}

M.AMBER = "#ffb000" -- the same amber as Ajar's icons, on every theme

local STATES = { on = true, off = true, external = true, stale = true, unknown = true }

-- Reads `ajar status --json`. Anything unexpected becomes "unavailable".
function M.parse(text)
    local st = noctalia.json.decode(text or "")
    if type(st) ~= "table" or not STATES[st.state] then
        return { state = "unavailable" }
    end
    return {
        state = st.state,
        remindAt = if type(st.remind_at) == "string" then string.sub(st.remind_at, 12, 16) else nil,
    }
end

function M.current()
    return noctalia.state.get("status") or { state = "unavailable" }
end

-- Is sudo passwordless, or might it be? "unknown" counts as open, never as closed.
function M.isOpen(st)
    return st.state == "on" or st.state == "external" or st.state == "unknown"
end

function M.title(st)
    if st.state == "on" and st.remindAt then
        return noctalia.tr("state.on_reminder", { time = st.remindAt })
    end
    return noctalia.tr("state." .. st.state)
end

function M.glyph(st)
    return if M.isOpen(st) then "door-enter" else "door"
end

-- Ask the service to run `ajar` with these words.
function M.send(...)
    noctalia.state.set("command", { words = { ... }, at = noctalia.nowMs() })
end

function M.toggle(st)
    if st.state == "unavailable" then
        noctalia.notifyError("Ajar", noctalia.tr("hint.unavailable"))
    elseif M.isOpen(st) then
        M.send("off", "--notify")
    else
        M.send("on", "--notify")
    end
end

return M
