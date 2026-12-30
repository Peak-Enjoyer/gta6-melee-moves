-- Melee Moves 1.0: pick a takedown from a menu, or let every punch be a different one.
-- For LMB 0.9.1 + VISE 1.2.1 (game build 1.0.2.1). Offline story mode only.
--
-- Open IVY (F6, or RB + D-pad right) and pick Melee Moves; it is in the shared Mods list (F7) too.
--   Random Melee   while it is on, the attack button does another of the game's own attacks each time.
--                  It stays on until you switch it off, also after a restart.
--   a move         the menu closes and you do it to the person right in front of you.
-- With empty hands, on foot and outside missions. Only on the same ordinary adults as Gunpoint
-- Orders (lib/gunpoint_orders_people.luau); with anybody else the game's own attack happens.
-- Needs lib/melee_moves_data.luau. Remove the mod by deleting these two files.

local UI = require("ui_kit")
local People = require("gunpoint_orders_people")
local Data = require("melee_moves_data")

local MENU_RANGE = 4.0      -- how far away the person for a menu move may be (metres)
local PUNCH_RANGE = 2.1     -- and for the attack button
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

local function anim(what, ...)
    local ok, result = pcall(vise.anim[what], ...)
    if not ok then
        if not reported[what] then
            reported[what] = true
            log("anim." .. what .. " failed: " .. tostring(result))
        end
        return nil
    end
    return result
end

local message, message_until = nil, 0

local function tell(text)
    message, message_until = text, clock + 2.5
end

local me = nil
local on_mission = false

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
        and not is_true("ENTITY::IS_ENTITY_A_MISSION_ENTITY", ped)
        and not is_true("PED::IS_PED_RAGDOLL", ped)
        and not in_vehicle(ped)
end

local function can_fight()
    return me ~= nil and not on_mission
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
-- Doing a move: both play their half of it at the same time
---------------------------------------------------------------------------

local job = nil

-- How far apart the two stand when a move starts (metres), by the kind of move. The game keeps this
-- inside the animation, where a script cannot read it, so these are set by eye.
local REACH = {
    { "running_tackle", 1.5 },
    { "@back_onknee", 0.4 }, { "@back_climb", 0.35 }, { "unarmed@back", 0.38 }, { "@back@", 0.38 }, -- seen in the game
    { "@guillotine", 0.5 }, { "@triangle", 0.5 }, { "@front_hold", 0.6 }, { "unarmed@front@", 0.6 },
    { "att_onknee", 0.95 }, { "_d1", 0.7 }, { "_d3", 1.5 }, { "_dist_close", 0.7 }, { "_d2", 1.05 },
    { "", 0.95 }, -- punches and kicks of a combination
}

local function reach_of(step)
    local name = step[1] .. "@" .. step[2]
    for _, entry in ipairs(REACH) do
        if string.find(name, entry[1], 1, true) ~= nil then
            return entry[2]
        end
    end
    return 0.95
end

local rag = buffer.create(128)

local function hold_events(ped, on)
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, on)
end

local function gap(j)
    local x, y = place(me)
    local px, py = place(j.ped)
    if x == nil or px == nil then
        return -1
    end
    return math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
end

-- Both go half of the way, so that nobody jumps.
local function line_up(j)
    local o, want = j.origin, reach_of(j.steps[1])
    local dx, dy = -math.sin(o.heading), math.cos(o.heading)
    local mine = math.clamp((j.first_gap - want) / 2, -0.6, 0.6)
    local mx, my = o.x + dx * mine, o.y + dy * mine
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", me, mx, my, o.z, false, false, false, 0.0)
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", j.ped,
        mx + dx * want, my + dy * want, j.z, false, false, false, 0.0)
    call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, o.heading)
    call("ENTITY::SET_ENTITY_HEADING", "h,f32->", j.ped,
        j.from == "rear" and o.heading or (o.heading + math.pi) % (2 * math.pi))
    j.want = want
end

local function play_step(j)
    local step = j.steps[j.at]
    local opts = { loop = false, hold_last_frame = true, blend_in = 0.12, blend_out = 0.25 }
    if j.at == 1 then
        line_up(j)
    end
    anim("play", me, step[1], step[2] .. "_att", opts)
    anim("play", j.ped, step[1], step[2] .. "_vic", opts)
    j.step_from = clock
    j.my_end, j.their_end = clock + step[3], clock + step[4]
    j.measure_at = clock + 0.15
end

local function begin(ped, name, from, ends, steps)
    local x, y, z = place(me)
    local px, py, pz = place(ped)
    if job ~= nil or x == nil or px == nil then
        return false
    end
    local heading = math.atan2(-(px - x), py - y)
    job = {
        ped = ped, name = name, from = from, ends = ends, steps = steps, at = 0,
        origin = { x = x, y = y, z = z, heading = heading }, z = pz, asked_at = clock,
    }
    job.first_gap = gap(job)
    hold_events(ped, true)
    call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, heading)
    for _, step in ipairs(steps) do
        anim("request_dict", step[1])
    end
    return true
end

local function knock_out(ped)
    call("TASK::TASK_KNOCKED_OUT", "h,i32,b->", ped, 0, false)
end

local function fall_over(ped)
    buffer.fill(rag, 0, 0, 128)
    buffer.writeu32(rag, 0, 0x4349E22B) -- relax
    buffer.writei32(rag, 4, 1500)
    buffer.writei32(rag, 8, 3000)
    call("PED::_REQUEST_RAGDOLL_FOR_PED", "h,buf->b", ped, rag)
end

-- What happens to them after the last step.
local function let_go(j)
    if j.gone then
        return
    end
    j.gone = true
    if not is_true("ENTITY::DOES_ENTITY_EXIST", j.ped) then
        return
    end
    hold_events(j.ped, false)
    if is_true("ENTITY::IS_ENTITY_DEAD", j.ped) then
        return
    elseif j.ends == "ko" then
        knock_out(j.ped)
    elseif j.ends == "down" then
        fall_over(j.ped)
    else
        call("TASK::CLEAR_PED_TASKS", "h,b,b->", j.ped, false, false)
        if math.random() < 0.5 then
            call("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", j.ped, me, 0, 16, 0, 0)
        else
            call("TASK::TASK_FLEE_PED", "h,h,i32,u64->", j.ped, me, 4, "0x0000000000000000")
        end
    end
end

local function finish(j)
    let_go(j)
    local step = j.steps[math.max(j.at, 1)]
    if me ~= nil and step ~= nil then
        anim("stop", me, step[1], step[2] .. "_att", 0.25)
    end
    job = nil
end

local function run_job()
    local j = job
    if j == nil then
        return
    elseif me == nil or is_true("ENTITY::IS_ENTITY_DEAD", me) or not is_true("ENTITY::DOES_ENTITY_EXIST", j.ped) then
        finish(j)
        return
    end
    call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY", "h,h,b->", me, j.ped, true)
    if j.at == 0 then
        for _, step in ipairs(j.steps) do
            if anim("has_dict_loaded", step[1]) ~= true then
                if clock - j.asked_at > 3 then
                    log("this move did not load: " .. step[1])
                    j.ends = "stand"
                    finish(j)
                end
                return
            end
        end
        j.at = 1
        play_step(j)
        return
    end
    if j.at == 1 and j.measure_at ~= nil and clock >= j.measure_at then
        j.measure_at = nil
        note(string.format("%s, %s: %.2f m apart, moved to %.2f, now %.2f", j.name, j.from, j.first_gap, j.want, gap(j)))
    end
    if j.at < #j.steps then
        if clock >= math.min(j.my_end, j.their_end) - 0.12 then
            j.at += 1
            play_step(j)
        end
        return
    end
    if clock >= j.their_end - 0.15 then
        if not j.gone then
            note(string.format("%s ends as %s, %.2f m apart", j.name, j.ends, gap(j)))
        end
        let_go(j)
    end
    if clock >= j.my_end - 0.2 and j.gone then
        finish(j)
    end
end

---------------------------------------------------------------------------
-- Which moves you have
---------------------------------------------------------------------------

local WHO = { [0x072B3FF4] = "j", [0xD058819F] = "l" }
local who = "j"

local function my_menu()
    local list = {}
    for i, move in ipairs(Data.MENU) do
        if move.who == who then
            list[#list + 1] = { id = "move" .. i, move = move }
        end
    end
    return list
end

-- Attacks are dealt like shuffled cards: each comes once before any comes back.
local decks = {}

local function deal(side)
    local name = who .. side
    local deck = decks[name]
    if deck == nil or deck.left == 0 then
        if deck == nil then
            deck = { cards = {} }
            for _, entry in ipairs(Data.RANDOM) do
                if (entry[1] == who or entry[1] == "b") and entry[2] == side then
                    table.insert(deck.cards, entry)
                end
            end
            decks[name] = deck
        end
        deck.left = #deck.cards
    end
    local i = math.random(1, deck.left)
    local card = deck.cards[i]
    deck.cards[i], deck.cards[deck.left] = deck.cards[deck.left], card
    deck.left -= 1
    return card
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
        tell(on_mission and "Not during a mission" or "Empty your hands and stand on foot first")
        return
    end
    local ped = find_target(MENU_RANGE)
    if ped == nil then
        tell("Nobody is close enough in front of you")
        return
    end
    take_over(ped)
    begin(ped, move.label, move.from, move.ends, move.steps)
end

---------------------------------------------------------------------------
-- Random Melee
---------------------------------------------------------------------------

local MELEE_ATTACK = 0xB2F377E8
local JUMP = 0xD9D0E1C0 -- the same button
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
    if clock >= next_look then
        next_look = clock + 0.12
        near = can_fight() and find_target(PUNCH_RANGE) or nil
    end
    if near == nil then
        return
    end
    -- Only while somebody is within reach: the button is this mod's then.
    call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, MELEE_ATTACK, false)
    call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, JUMP, false)
    if not pressed then
        return
    end
    local pose = take_over(near)
    if pose == "knees" then
        local knees = {}
        for _, move in ipairs(Data.MENU) do
            if move.who == who and move.from == "knees" then
                knees[#knees + 1] = move
            end
        end
        local move = knees[math.random(1, #knees)]
        begin(near, move.label, move.from, move.ends, move.steps)
    else
        local card = deal(side_of(near))
        if card ~= nil then
            begin(near, card[4][2], card[2], card[3], { card[4] })
        end
    end
    near = nil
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
    rows[#rows + 1] = { header = true, label = "Buttons In The Normal Game" }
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
        if i ~= nil and Data.MENU[i] ~= nil then
            pick_move(Data.MENU[i])
        end
    end
end

local function shared_title()
    return "Melee Moves", "Takedowns, and a different punch every time", random_on and "Random" or "Ready"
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
        { desc = "Every press of the attack button does another attack. Stays on until you switch it off." })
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

UI.register("Melee Moves", page, { desc = "Takedowns to pick from, and a different punch every time." })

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
        on_mission = call("VISE::_IS_MISSION_ACTIVE", "->b") == true
        who = WHO[call("PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)] or "j"
    end
    start_picked()
    random_melee()
    run_job()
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
    if reason ~= "shutdown" and job ~= nil and vise.native.available() then
        pcall(finish, job)
    end
end)

log("loaded: " .. #Data.MENU .. " moves in the menu, " .. #Data.RANDOM .. " for Random Melee, which is " .. (random_on and "on" or "off"))
