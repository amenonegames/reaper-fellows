--[[
  @author amenonegames
  @license MIT
  @noindex
  @about Opens nvk_SEARCH on all result types with Visual FX (screenshots)
    off. Meant for the keyboard shortcut that opens the search
]]
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local SL = dofile(dir .. 'SearchLauncher_lib.lua')
SL.Launch({filter = 'all', visual = false})
reaper.defer(function() end) -- no undo point for the launch itself
