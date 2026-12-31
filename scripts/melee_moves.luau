-- Melee Moves 2.0: every press of the attack button does another of the game's own melee moves.
-- For LMB 0.9.1 + VISE 1.2.1 (game build 1.0.2.1). Offline story mode only.
--
-- Open IVY (F6, or RB + D-pad right) and pick Melee Moves; it is in the shared Mods list (F7) too.
--   Random Melee   while it is on, the attack button does one of the game's shortcuts, another one
--                  each time. It stays on until you switch it off, also after a restart.
--   a move         the menu closes and you do it to the person right in front of you.
-- The mod only presses the game's own buttons for you (see lib/melee_moves_data.luau), so the game
-- lines people up, animates them and works out the damage, as when you do it yourself.
-- With empty hands and on foot, in missions too, on the same adults as Gunpoint Orders
-- (lib/gunpoint_orders_people.luau); with anybody else the button does what it always does.
-- Remove the mod by deleting this file and lib/melee_moves_data.luau.

local UI = require("ui_kit")
local People = require("gunpoint_orders_people")
local Data = require("melee_moves_data")

local MENU_RANGE = 2.6      -- how far away the person for a menu move may be (metres)
local PUNCH_RANGE = 2.1     -- and for the attack button
local RUN_RANGE = 5.0       -- and while you run at somebody
local RUN_SPEED = 3.2       -- metres per second that count as running
local VERBOSE = true        -- writes what happens to vise.log, for testing

local NOBODY = string.rep("\0", 16)
local POOL_PED = 0

---------------------------------------------------------------------------
-- Settings and small helpers
---------------------------------------------------------------------------

local random_on = vise.storage.get("random") == true
local attack_button = vise.storage.get("button") == "B" and "B" or "X"

local clock = 0
local reported = {}

local function log(text)
    vise.log(string.sub("melee_moves: " .. text, 1, 250))
end

local function note(text)
    if VERBOSE then
        log(text)
    end
end

-- Calls the game. Gives nil when the call fails, and logs each failing call once.
local function call(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok then
        if not reported[name] then
            reported[name] = true
            log(name .. " failed: " .. tostring(a))
        end
        return nil
    end
    return a, b, c
end

local message, message_until = nil, 0

local function tell(text)
    message, message_until = text, clock + 2.5
end

local me = nil

local function place(entity)
    return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", entity, true)
end

-- Angles are in radians: 0 looks along +Y, a quarter turn looks along -X.
local function heading_of(entity)
    return call("ENTITY::GET_ENTITY_HEADING", "h->f32", entity) or 0
end

local function turn_between(a, b)
    return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
end

local function is_true(name, entity)
    return call(name, "h->b", entity) == true
end

local function in_vehicle(ped)
    return call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false) == true
end

local function hex_of(handle)
    return (string.gsub(handle, ".", function(c)
        return string.format("%02X", string.byte(c))
    end))
end

---------------------------------------------------------------------------
-- Who is in front of you
---------------------------------------------------------------------------

local function may_hit(ped)
    return ped ~= me
        and is_true("ENTITY::DOES_ENTITY_EXIST", ped)
        and not is_true("ENTITY::IS_ENTITY_DEAD", ped)
        and People.sex(call("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)) ~= nil
        and not is_true("PED::IS_PED_RAGDOLL", ped)
        and not in_vehicle(ped)
end

local function can_fight()
    return me ~= nil
        and not is_true("ENTITY::IS_ENTITY_DEAD", me)
        and not is_true("PED::IS_PED_RAGDOLL", me)
        and not in_vehicle(me)
        and call("WEAPON::IS_PED_ARMED", "h,i32->b", me, 7) ~= true
end

-- The nearest person within range and in front of you.
local function find_target(range)
    local x, y, z = place(me)
    if x == nil then
        return nil
    end
    local looking = heading_of(me)
    local best, best_at = nil, range
    local count = call("VISE::_POOL_SNAPSHOT", "i32->i32", POOL_PED) or 0
    for i = 0, math.min(count, 1000) - 1 do
        local ped = call("VISE::_POOL_SNAPSHOT_AT", "i32,i32->h", POOL_PED, i)
        if ped ~= nil and ped ~= NOBODY and ped ~= me then
            local px, py, pz = place(ped)
            if px ~= nil and math.abs(pz - z) < 1.2 then
                local dx, dy = px - x, py - y
                local far = math.sqrt(dx * dx + dy * dy)
                if far < best_at and turn_between(math.atan2(-dx, dy), looking) < 1.2 and may_hit(ped) then
                    best, best_at = ped, far
                end
            end
        end
    end
    return best, best_at
end

-- "rear" when you stand behind them.
local function side_of(ped)
    local x, y = place(me)
    local px, py = place(ped)
    return turn_between(heading_of(ped), math.atan2(-(px - x), py - y)) < 1.0 and "rear" or "front"
end

-- Somebody Gunpoint Orders holds: it lets go of them, and says how they are.
local function take_over(ped)
    local ok, pose = pcall(vise.exports.call, "gunpoint_orders.hand_over", hex_of(ped))
    return ok and pose or nil
end

---------------------------------------------------------------------------
-- Pressing buttons
---------------------------------------------------------------------------

-- The game's controls behind each button. The first of each row is certain; the others are names
-- that may exist: pressing one that does not does nothing.
local CONTROLS = {
    X = { 0xB2F377E8 },                                        -- melee attack
    RT = { 0x07CE1E61, vise.joaat("INPUT_MELEE_GRAPPLE"), vise.joaat("INPUT_MELEE_GRAPPLE_ATTACK") }, -- attack
    A = { vise.joaat("INPUT_MELEE_BLOCK") },
    RUN = { 0x8FFC75D6 },                                      -- sprint
}
local MOVE_LR, MOVE_UD = vise.joaat("INPUT_MOVE_LR"), vise.joaat("INPUT_MOVE_UD")
local JUMP = 0xD9D0E1C0 -- on the same button as the melee attack

local function press(control, value)
    call("PAD::SET_CONTROL_VALUE_NEXT_FRAME", "i32,u32,f32->b", 0, control, value)
end

local function hold_off(control)
    call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, false)
end

local TURN = { to = 0, left = math.pi / 2, back = math.pi, right = -math.pi / 2 }

-- Pushes the stick towards, away from or beside somebody, whichever way the camera looks.
local function push_stick(ped, way)
    local x, y = place(me)
    local px, py = place(ped)
    local _, _, camera = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
    if x == nil or px == nil or camera == nil then
        return
    end
    local angle = math.atan2(-(px - x), py - y) + TURN[way] - camera
    press(MOVE_LR, -math.sin(angle))
    press(MOVE_UD, -math.cos(angle)) -- up is negative
end

---------------------------------------------------------------------------
-- Doing a move
---------------------------------------------------------------------------

local job = nil

local function grabbing(ped)
    return (call("PED::GET_PED_GRAPPLE_STATE", "h->i32", me) or 0) ~= 0
        or is_true("PED::GET_PED_IS_BEING_GRAPPLED", ped)
end

local function health_of(ped)
    return call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped) or 0
end

local function begin(ped, move)
    local x, y = place(me)
    local px, py = place(ped)
    if job ~= nil or x == nil or px == nil then
        return
    end
    local towards = math.atan2(-(px - x), py - y)
    if move.from ~= "run" and turn_between(heading_of(me), towards) > 0.35 then
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, towards)
    end
    job = { ped = ped, move = move, at = 1, step_from = clock, health = health_of(ped), from = clock }
end

local results = {} -- moves whose effect is looked at a moment later

local function finish(j, why)
    job = nil
    results[#results + 1] = { j = j, why = why, at = clock + 1.5 }
end

-- Presses this frame's buttons. The real attack button is held off unless the move wants it.
local function run_job()
    local j = job
    if j == nil then
        return
    elseif is_true("ENTITY::IS_ENTITY_DEAD", me) or is_true("PED::IS_PED_RAGDOLL", me)
        or not is_true("ENTITY::DOES_ENTITY_EXIST", j.ped) then
        finish(j, "stopped")
        return
    end
    local step = j.move.steps[j.at]
    local buttons, stick = step[2], step[3]
    local wants_x = false
    for name in string.gmatch(buttons, "%a+") do
        wants_x = wants_x or name == "X"
        for _, control in ipairs(CONTROLS[name]) do
            press(control, 1.0)
        end
    end
    if not wants_x then
        hold_off(CONTROLS.X[1])
    end
    hold_off(JUMP)
    if stick ~= nil then
        push_stick(j.ped, stick)
    end
    local took = clock - j.step_from
    if step[4] == "grab" and took > 0.15 and grabbing(j.ped) then
        j.grabbed = true
        took = step[1]
    end
    if took >= step[1] then
        if step[4] == "grab" and not j.grabbed then
            finish(j, "no grab")
            return
        end
        j.at += 1
        j.step_from = clock
        if j.move.steps[j.at] == nil then
            finish(j, "done")
        end
    end
end

local function look_at_results()
    for i = #results, 1, -1 do
        local r = results[i]
        if clock >= r.at then
            table.remove(results, i)
            local ped = r.j.ped
            local after = "gone"
            if is_true("ENTITY::DOES_ENTITY_EXIST", ped) then
                after = r.j.health .. " to " .. health_of(ped) .. " health"
                    .. (is_true("PED::WAS_PED_KNOCKED_OUT", ped) and ", knocked out" or "")
                    .. (is_true("ENTITY::IS_ENTITY_DEAD", ped) and ", dead" or "")
            end
            note(string.format("%s (%s): %s%s, %s", r.j.move.label, r.j.move.from, r.why,
                r.j.grabbed and ", held them" or "", after))
        end
    end
end

---------------------------------------------------------------------------
-- Which moves you have
---------------------------------------------------------------------------

local WHO = { [0x072B3FF4] = "j", [0xD058819F] = "l" }
local who = "j"

local function my_menu()
    local list = {}
    for i, move in ipairs(Data.MOVES) do
        if move.who == who or move.who == "b" then
            list[#list + 1] = { id = "move" .. i, move = move }
        end
    end
    return list
end

-- Picks a move that fits, by its weight, and none of the last three.
local recent = {}

local function pick_random(from)
    local fits, total = {}, 0
    for _, entry in ipairs(my_menu()) do
        if entry.move.from == from and table.find(recent, entry.id) == nil then
            fits[#fits + 1] = entry
            total += entry.move.weight
        end
    end
    local at = math.random() * total
    for _, entry in ipairs(fits) do
        at -= entry.move.weight
        if at <= 0 then
            table.insert(recent, 1, entry.id)
            recent[from == "front" and 4 or 2] = nil
            return entry.move
        end
    end
    return nil
end

local waiting = nil -- a move picked in the menu, until the menu is closed

local function pick_move(move)
    waiting = { move = move, at = clock + 0.45 }
end

local function start_picked()
    if waiting == nil or clock < waiting.at or UI.busy() then
        return
    end
    local move = waiting.move
    waiting = nil
    if not can_fight() then
        tell("Empty your hands and stand on foot first")
        return
    end
    local ped = find_target(move.from == "run" and RUN_RANGE or MENU_RANGE)
    if ped == nil then
        tell("Nobody is close enough in front of you")
        return
    elseif move.from == "rear" and side_of(ped) ~= "rear" then
        tell("Stand behind them for this one")
        return
    end
    take_over(ped)
    begin(ped, move)
end

---------------------------------------------------------------------------
-- Random Melee
---------------------------------------------------------------------------

local near, next_look = nil, 0
local was_down = false

local function ivy_open()
    if not vise.exports.has("ivy.busy") then
        return false
    end
    local ok, open = pcall(vise.exports.call, "ivy.busy")
    return ok and open == true
end

local function random_melee()
    local down = vise.input.pad_is_down(attack_button) == true
    local pressed = down and not was_down
    was_down = down
    if not random_on or job ~= nil or UI.busy() or ivy_open() then
        near = nil
        return
    end
    local running = (call("ENTITY::GET_ENTITY_SPEED", "h->f32", me or NOBODY) or 0) > RUN_SPEED
    if clock >= next_look then
        next_look = clock + 0.12
        near = can_fight() and find_target(running and RUN_RANGE or PUNCH_RANGE) or nil
    end
    if near == nil then
        return
    end
    -- Only while somebody is within reach: the button is this mod's then.
    hold_off(CONTROLS.X[1])
    hold_off(JUMP)
    if pressed then
        take_over(near)
        local move = pick_random(running and "run" or side_of(near))
        if move ~= nil then
            begin(near, move)
        end
        near = nil
    end
end

---------------------------------------------------------------------------
-- Menus: the page in IVY and in the shared Mods list
---------------------------------------------------------------------------

local function set_random(on)
    random_on = on
    vise.storage.set("random", on)
    note("random melee " .. (on and "on" or "off"))
end

local function set_button()
    attack_button = attack_button == "X" and "B" or "X"
    vise.storage.set("button", attack_button)
end

-- For IVY: { header = true, label } or { id, label, value, once = true, close = true }.
local function shared_rows()
    local rows = {
        { id = "random", label = "Random Melee", value = random_on and "On" or "Off" },
        { id = "button", label = "Attack Button", value = attack_button },
    }
    local group = nil
    for _, entry in ipairs(my_menu()) do
        if entry.move.group ~= group then
            group = entry.move.group
            rows[#rows + 1] = { header = true, label = group }
        end
        rows[#rows + 1] = { id = entry.id, label = entry.move.label, value = entry.move.keys, once = true, close = true }
    end
    rows[#rows + 1] = { header = true, label = "Other Buttons" }
    for i, entry in ipairs(Data.BUTTONS) do
        rows[#rows + 1] = { id = "info" .. i, label = entry[1], value = entry[2], once = true, info = true }
    end
    return rows
end

local function shared_change(id)
    if id == "random" then
        set_random(not random_on)
    elseif id == "button" then
        set_button()
    else
        local i = tonumber(string.match(id, "^move(%d+)$") or "")
        if i ~= nil and Data.MOVES[i] ~= nil then
            pick_move(Data.MOVES[i])
        end
    end
end

local function shared_title()
    return "Melee Moves", "A different move every time you attack", random_on and "Random" or "Ready"
end

for name, fn in pairs({ rows = shared_rows, change = shared_change, title = shared_title }) do
    local ok, problem = pcall(vise.exports.provide, "melee_moves." .. name, fn)
    if not ok then
        log("not shared with IVY: " .. tostring(problem))
    end
end

local page = {}

function page.open()
    local moves, buttons = {}, {}
    moves[1] = UI.toggle("Random Melee", random_on, set_random,
        { desc = "Every press of the attack button does another of the game's own moves. Stays on until you switch it off." })
    moves[2] = UI.choice("Attack Button", { "X", "B" }, attack_button == "X" and 1 or 2, set_button,
        { desc = "B when you use the Classic controls." })
    local group = nil
    for _, entry in ipairs(my_menu()) do
        if entry.move.group ~= group then
            group = entry.move.group
            moves[#moves + 1] = UI.header(group)
        end
        moves[#moves + 1] = UI.action(entry.move.label, function()
            UI.close_all()
            pick_move(entry.move)
        end, { desc = "Normal buttons: " .. entry.move.keys })
    end
    for i, entry in ipairs(Data.BUTTONS) do
        buttons[i] = UI.info(entry[1], entry[2])
    end
    UI.page({ title = "Melee Moves", tabs = {
        { name = "Moves", rows = moves },
        { name = "Buttons", rows = buttons },
    } }):open()
end

UI.mods_pad = nil -- no controller buttons for the Mods list: LB + RB belongs to the weapon wheel
UI.register("Melee Moves", page, { desc = "A different move every time you attack." })

UI.hud(function()
    if message ~= nil and clock < message_until then
        UI.draw.text(message, UI.draw.width() / 2, UI.draw.height() / 2 + 120,
            { size = 21, face = "bold", color = UI.look.colors.text, align = "center", shadow = true })
    end
end)

---------------------------------------------------------------------------
-- Every frame
---------------------------------------------------------------------------

local next_check = 0

local function game_tick()
    me = call("PLAYER::PLAYER_PED_ID", "->h")
    if me == nil or not vise.native.handle_valid(me) then
        me = nil
        return
    end
    if clock >= next_check then
        next_check = clock + 0.5
        who = WHO[call("PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)] or "j"
    end
    start_picked()
    random_melee()
    run_job()
    look_at_results()
end

vise.on_tick(function(dt)
    clock += dt
    if vise.native.available() then
        local ok, problem = pcall(game_tick)
        if not ok and not reported.tick then
            reported.tick = true
            log("stopped by an error: " .. tostring(problem))
        end
    end
    local ok, problem = pcall(UI.tick, dt)
    if not ok and not reported.ui then
        reported.ui = true
        log("drawing failed: " .. tostring(problem))
    end
end)

vise.on_unload(function(reason)
    job = nil -- nothing to undo: the buttons are let go by themselves
end)

log("loaded: " .. #Data.MOVES .. " moves, Random Melee is " .. (random_on and "on" or "off"))
