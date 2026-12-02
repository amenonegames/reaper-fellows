--[[
  @author amenonegames
  @license MIT
  @noindex
  @about Opens nvk_SEARCH on FX with Visual FX (screenshots) on. Adds to the
    track under the mouse; without one, to the selected tracks. Meant for
    Mouse Modifiers > Track control panel > double click
]]
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local SL = dofile(dir .. 'SearchLauncher_lib.lua')
SL.Launch({filter = 'fx', visual = true, mouse_track = true})
reaper.defer(function() end) -- no undo point for the launch itself
