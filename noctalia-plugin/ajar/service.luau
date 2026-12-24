--!nonstrict
-- Keeps the state fresh for the door, the tile and the menu, and runs `ajar` for them.

local status = require("./status.luau")

-- Absolute paths only: a PATH lookup would let anything that can write ~/.local/bin decide
-- which program the door runs (and so which program asks for your password).
local AJAR = if noctalia.fileExists("/usr/bin/ajar") then "/usr/bin/ajar" else "/usr/local/bin/ajar"
local SUDOERS_D = "/etc/sudoers.d"
local SLOW_POLL_MS = 60000

noctalia.setUpdateInterval(1000)

local changedAt = nil
local checkedAt = 0
local checking, again = false, false

local function refresh()
    if checking then
        again = true
        return
    end
    checking = true
    checkedAt = noctalia.nowMs()
    local started = noctalia.runAsync({ AJAR, "status", "--json" }, function(result)
        checking = false
        noctalia.state.set("status", status.parse(if result.exitCode == 0 then result.stdout else ""))
        if again then
            again = false
            refresh()
        end
    end)
    if not started then
        checking = false
        noctalia.state.set("status", { state = "unavailable" })
    end
end

-- Turning on or off changes the folder's time, also when it was done in a terminal. Reading
-- that time is almost free, so sudo itself is only asked when something may have changed.
function update()
    local info = noctalia.fileInfo(SUDOERS_D)
    local mtime = if info then info.mtime else nil
    if mtime ~= changedAt or noctalia.nowMs() - checkedAt > SLOW_POLL_MS then
        changedAt = mtime
        refresh()
    end
end

function onResume()
    refresh()
end

noctalia.state.watch("command", function(command)
    if type(command) ~= "table" then
        return
    end
    local argv = { AJAR }
    for _, word in command.words do
        table.insert(argv, word)
    end
    if command.words[1] == "remind" then
        -- Reminders do not touch sudoers.d, so look again when the command is done.
        noctalia.runAsync(argv, function()
            refresh()
        end)
    else
        -- Without a callback there is no time limit: the password dialog may stay open as long
        -- as needed. `ajar --notify` reports problems itself, and update() sees the change.
        noctalia.runAsync(argv)
    end
end)

refresh()
