MELEE MOVES
===========

Version 2.0


WHAT IT IS
----------

Every press of the attack button does another of the game's own melee
moves: combinations, kicks, grabs, throws, chokes, tackles and more. You
can also pick one move from a list.

For OFFLINE story mode only.


WHAT YOU NEED FIRST
-------------------

  - GTA VI, build 1.0.2.1, running with LMB (LarpMoreBetter) 0.9.1
  - VISE 1.2.1, already installed

These are the versions it was made for. Other versions may work, but
nobody has tried them.


HOW TO INSTALL
--------------

  1. On GitHub, open this project, click "Releases" on the right and
     download the .zip file of the newest version.
  2. Close the game.
  3. Unzip the file.
  4. Open your game folder. It is the one with larp.exe in it. VISE has
     already made a folder called "scripts" there.
  5. Copy the "scripts" folder from the zip into the game folder.
     Do not delete the old "scripts" folder: VISE needs what is in it.
     If Windows asks, choose to replace the files.
  6. Start the game and load your save.

These files must be there in the end:

  scripts\melee_moves.luau
  scripts\lib\melee_moves_data.luau
  scripts\lib\gunpoint_orders_people.luau   (shared with Gunpoint Orders)

Nothing goes into the "plugins" folder.


HOW TO USE IT
-------------

Open the shared Mods list with F7, or the IVY menu (F6, or RB + D-pad
right) if you have it, and pick Melee Moves.

  Random Melee: On    your attack button (X) does another move each time
  Pick a move         stand in front of somebody; the menu closes and
                      you do that move

Only with empty hands and on foot. It works in missions too.


UPDATE
------

Close the game and copy the new "scripts" folder over the old one.
Your settings stay: they are in scripts\.data in the game folder.


REMOVE
------

Close the game and delete:

  scripts\melee_moves.luau
  scripts\lib\melee_moves_data.luau
  scripts\lib\gunpoint_orders_people.luau   (not if you use Gunpoint Orders)


YOUR SETTINGS
-------------

They are in scripts\.data\melee_moves.json in the game folder. The folder
"my-save" in this project has a copy from the day of the backup.


IF SOMETHING DOES NOT WORK
--------------------------

  Nothing happens in the game
    Look for scripts\scripts in your game folder. If it is there, the
    folder was copied one level too deep: move the files up.

  Something else
    Open vise.log in your game folder and search for "melee_moves".
    The reason is usually there.


CREDITS
-------

VISE, LMB and GTA VI belong to their own makers and are not included.
