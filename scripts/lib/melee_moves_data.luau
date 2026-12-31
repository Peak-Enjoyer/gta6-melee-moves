-- Melee Moves: the game's own melee shortcuts (scripts/lib/melee_moves_data.luau)
--
-- Each move is a row of button presses, done for you with the game's own controls. The game does
-- the rest: it lines the two of you up, picks the animation and works out the damage.
-- Inputs from the guides of xboxplay.games, stack-archive.com and allthings.how (December 2026).
--
-- who: j = Jason, l = Lucia, b = both.   from: front, rear or run (you are running at them).
-- weight: how often Random Melee picks it.   keys: what you would press yourself.
-- steps: { seconds, buttons, stick, "grab" }
--   buttons   "X", "RT", "A" or "RUN", several with spaces, "" for none
--   stick     seen from you: "to" them, "back", "left", "right", or nil
--   "grab"    goes on as soon as you hold them; without a grab the move ends there

local Data = {}

local GRAB = { 1.2, "RT", nil, "grab" }

Data.MOVES = {
    -- Punches and kicks
    { who = "b", from = "front", weight = 2, group = "Punches And Kicks", label = "Quick Combination", keys = "X, X, X",
      steps = { { 0.1, "X" }, { 0.28, "" }, { 0.1, "X" }, { 0.28, "" }, { 0.1, "X" } } },
    { who = "b", from = "front", weight = 2, group = "Punches And Kicks", label = "Long Combination", keys = "X, X, X, X",
      steps = { { 0.1, "X" }, { 0.28, "" }, { 0.1, "X" }, { 0.28, "" }, { 0.1, "X" }, { 0.28, "" }, { 0.1, "X" } } },
    { who = "b", from = "front", weight = 3, group = "Punches And Kicks", label = "Heavy Attack", keys = "Hold X",
      steps = { { 0.7, "X" } } },
    { who = "b", from = "front", weight = 2, group = "Punches And Kicks", label = "Combination, Heavy End", keys = "X, X, hold X",
      steps = { { 0.1, "X" }, { 0.28, "" }, { 0.1, "X" }, { 0.28, "" }, { 0.7, "X" } } },
    { who = "b", from = "front", weight = 2, group = "Punches And Kicks", label = "Side Kick Left", keys = "Stick left + X",
      steps = { { 0.12, "", "left" }, { 0.5, "X", "left" } } },
    { who = "b", from = "front", weight = 2, group = "Punches And Kicks", label = "Side Kick Right", keys = "Stick right + X",
      steps = { { 0.12, "", "right" }, { 0.5, "X", "right" } } },
    { who = "l", from = "front", weight = 3, group = "Punches And Kicks", label = "Flying Kick", keys = "Stick up, hold X",
      steps = { { 0.12, "", "to" }, { 0.7, "X", "to" } } },
    { who = "l", from = "front", weight = 2, group = "Punches And Kicks", label = "Knee Kick", keys = "Stick back, hold X",
      steps = { { 0.12, "", "back" }, { 0.7, "X", "back" } } },

    -- Grabs
    { who = "b", from = "front", weight = 3, group = "Grabs", label = "Grab And Punch", keys = "Hold RT, X, X, X",
      steps = { GRAB, { 0.1, "RT X" }, { 0.4, "RT" }, { 0.1, "RT X" }, { 0.4, "RT" }, { 0.1, "RT X" }, { 0.4, "RT" } } },
    { who = "b", from = "front", weight = 2, group = "Grabs", label = "Throw Away", keys = "Hold RT, stick + RT",
      steps = { GRAB, { 0.25, "RT", "to" }, { 0.12, "", "to" }, { 0.15, "RT", "to" } } },
    { who = "b", from = "front", weight = 2, group = "Grabs", label = "Throw To The Side", keys = "Hold RT, stick side + RT",
      steps = { GRAB, { 0.25, "RT", "left" }, { 0.12, "", "left" }, { 0.15, "RT", "left" } } },
    { who = "j", from = "front", weight = 3, group = "Grabs", label = "Suplex", keys = "Hold RT + X, stick back + X",
      steps = { GRAB, { 1.0, "RT X" }, { 0.25, "RT", "back" }, { 0.15, "RT X", "back" }, { 0.4, "RT", "back" } } },
    { who = "j", from = "front", weight = 3, group = "Grabs", label = "Body Slam", keys = "Hold RT, stick up + X",
      steps = { GRAB, { 0.1, "RT X" }, { 0.45, "RT" }, { 0.25, "RT", "to" }, { 0.15, "RT X", "to" }, { 0.4, "RT", "to" } } },
    { who = "j", from = "front", weight = 2, group = "Grabs", label = "Forward Choke", keys = "Hold RT, stick back, tap X",
      steps = { GRAB, { 0.25, "RT", "back" }, { 0.1, "RT X", "back" }, { 0.25, "RT", "back" }, { 0.1, "RT X", "back" },
                { 0.25, "RT", "back" }, { 0.1, "RT X", "back" }, { 0.25, "RT", "back" }, { 0.1, "RT X", "back" } } },
    { who = "l", from = "front", weight = 3, group = "Grabs", label = "Leg Sweep", keys = "Hold RT, stick up + X",
      steps = { GRAB, { 0.25, "RT", "to" }, { 0.15, "RT X", "to" }, { 0.4, "RT", "to" } } },
    { who = "l", from = "front", weight = 3, group = "Grabs", label = "Triangle Choke", keys = "Hold RT, stick back + X",
      steps = { GRAB, { 0.25, "RT", "back" }, { 0.15, "RT X", "back" }, { 0.4, "RT", "back" } } },
    { who = "l", from = "front", weight = 2, group = "Grabs", label = "Arm Break", keys = "Hold RT, stick side, tap X",
      steps = { GRAB, { 0.25, "RT", "right" }, { 0.1, "RT X", "right" }, { 0.25, "RT", "right" }, { 0.1, "RT X", "right" },
                { 0.25, "RT", "right" }, { 0.1, "RT X", "right" } } },

    -- From behind
    { who = "b", from = "rear", weight = 3, group = "From Behind", label = "Choke Out", keys = "Behind: hold RT, tap X",
      steps = { GRAB, { 0.1, "RT X" }, { 0.2, "RT" }, { 0.1, "RT X" }, { 0.2, "RT" }, { 0.1, "RT X" }, { 0.2, "RT" },
                { 0.1, "RT X" }, { 0.2, "RT" }, { 0.1, "RT X" }, { 0.2, "RT" }, { 0.1, "RT X" } } },
    { who = "b", from = "rear", weight = 2, group = "From Behind", label = "Throw From Behind", keys = "Behind: hold RT, stick + RT",
      steps = { GRAB, { 0.25, "RT", "left" }, { 0.12, "", "left" }, { 0.15, "RT", "left" } } },
    { who = "j", from = "rear", weight = 3, group = "From Behind", label = "Suplex From Behind", keys = "Behind: hold RT, stick back + X",
      steps = { GRAB, { 0.25, "RT", "back" }, { 0.15, "RT X", "back" }, { 0.4, "RT", "back" } } },
    { who = "b", from = "rear", weight = 2, group = "From Behind", label = "Heavy Hit From Behind", keys = "Behind: hold X",
      steps = { { 0.7, "X" } } },

    -- Running
    { who = "b", from = "run", weight = 3, group = "Running", label = "Tackle", keys = "Sprint, then RT",
      steps = { { 0.25, "RUN", "to" }, { 0.2, "RUN RT", "to" } } },
    { who = "b", from = "run", weight = 2, group = "Running", label = "Clothesline", keys = "Sprint, then X",
      steps = { { 0.25, "RUN", "to" }, { 0.12, "RUN X", "to" } } },
    { who = "b", from = "run", weight = 2, group = "Running", label = "Dropkick", keys = "Sprint, hold X",
      steps = { { 0.25, "RUN", "to" }, { 0.7, "RUN X", "to" } } },
}

-- The rest of the buttons, to look up in the menu.
Data.BUTTONS = {
    { "Dodge", "A" },
    { "Block", "Hold A" },
    { "Counter", "A just before a hit, then X" },
    { "Slam Into A Wall", "Near a wall: hold RT, X" },
    { "Guillotine", "Staggered: RT, then X" },
    { "Jason: Rock Bottom", "A to dodge, then X" },
    { "Lucia: Spinning Kick", "Stick left or right, hold X" },
}

return Data
