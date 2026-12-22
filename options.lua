#include "scripts/config.lua"
#include "scripts/utility.lua"
#include "scripts/keybinds.lua"
#include "scripts/settings_ui.lua"

function init()
	settings_init()
end

function tick()
	settings_tick()
end

function draw()
	settings_draw(Menu, false)
end
