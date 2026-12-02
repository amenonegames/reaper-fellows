--[[
  SearchLauncher library (v0.1.0)
  @author amenonegames
  @license MIT
  @noindex

  Opens nvk_SEARCH 2 with a chosen filter and with Visual FX (plug-in
  screenshots) switched on or off for that launch.

  nvk_SEARCH takes the filter from ExtState, as its own "nvk_SEARCH - FX"
  scripts do. It has no such switch for Visual FX: that is the saved setting
  `visualfx` in its settings file, read when the window opens. So the launch
  scripts rewrite that one line just before starting nvk_SEARCH.
]]
local SL = {}

------------------------------- SETTINGS -------------------------------

SL.config = {
    -- nvk_SEARCH settings file. nil = the ReaPack location below the REAPER
    -- resource path
    settings_path = nil,
    -- Command ID of "Script: nvk_SEARCH.lua", the one its own launchers use
    search_command = '_RS42ab70fd2ac65e9a003787709bb85f18c36dee52',
    -- Places where a track under the mouse becomes the target
    -- (first word of what REAPER reports: tcp = track panel, mcp = mixer)
    mouse_targets = {tcp = true, mcp = true},
}

---------------------------- SETTINGS FILE -----------------------------

function SL.SettingsPath()
    if SL.config.settings_path then return SL.config.settings_path end
    local sep = package.config:sub(1, 1)
    return table.concat({reaper.GetResourcePath(), 'Scripts', 'nvk-ReaScripts',
        'SEARCH', 'nvk_SEARCH_cfg'}, sep)
end

-- Returns the settings text with `visualfx` set to `on`, and what happened:
--   'changed'  the line was rewritten
--   'same'     it already had that value (text returned unchanged)
--   'missing'  no single `visualfx = true/false` line was found (unchanged)
-- Only the bare key at the start of a line is touched; visualfx_columns and
-- a plug-in name that happens to contain the word are not.
function SL.SetVisualInText(text, on)
    local pattern = '([\r\n][ \t]*visualfx%s*=%s*)(%a+)'
    local count, current = 0, nil
    for _, value in text:gmatch(pattern) do
        count = count + 1
        current = value
    end
    if count ~= 1 or (current ~= 'true' and current ~= 'false') then
        return text, 'missing'
    end
    local wanted = on and 'true' or 'false'
    if current == wanted then return text, 'same' end
    local new_text = text:gsub(pattern, function(head) return head .. wanted end)
    return new_text, 'changed'
end

-- Sets Visual FX in the settings file. Returns true when the file now has the
-- wanted value, otherwise false and a reason. The file is written only when
-- the value differs and the result still compiles as Lua, and it is written
-- in binary mode so the line endings stay as they were.
function SL.SetVisual(on)
    local path = SL.SettingsPath()
    local file = io.open(path, 'rb')
    if not file then return false, 'not found: ' .. path end
    local text = file:read('a')
    file:close()
    if not text or text == '' then return false, 'empty: ' .. path end

    local new_text, status = SL.SetVisualInText(text, on)
    if status == 'same' then return true end
    if status == 'missing' then
        return false, 'no "visualfx = true/false" line in ' .. path
    end
    if not load(new_text, 'nvk_SEARCH_cfg', 't', {}) then
        return false, 'the edited settings would not load; left unchanged'
    end

    file = io.open(path, 'wb')
    if not file then return false, 'cannot write: ' .. path end
    file:write(new_text)
    file:close()
    return true
end

-------------------------------- TRACK ---------------------------------

-- The track whose panel (or mixer strip) is under the mouse, or nil
function SL.TrackUnderMouse()
    if not reaper.APIExists('GetThingFromPoint') then return nil end
    local x, y = reaper.GetMousePosition()
    local track, info = reaper.GetThingFromPoint(x, y)
    if not track then return nil end
    local place = tostring(info or ''):match('^(%a+)')
    if place and SL.config.mouse_targets[place] then return track end
    return nil
end

-- Makes `track` the only selected track and the last touched one, which is
-- where nvk_SEARCH adds FX
function SL.TargetTrack(track)
    reaper.SetOnlyTrackSelected(track)
    reaper.Main_OnCommand(40914, 0) -- Track: Set first selected track as last touched track
end

-------------------------------- LAUNCH --------------------------------

local warned = false
local function Warn(msg)
    if warned then return end
    warned = true
    reaper.ShowConsoleMsg('SearchLauncher: ' .. msg ..
        '\nnvk_SEARCH opens with its saved Visual FX setting.\n')
end

-- opts.filter       nvk_SEARCH filter: 'all', 'fx', 'action', ...
-- opts.visual       true/false = Visual FX for this launch; nil = leave as saved
-- opts.mouse_track  true = add FX to the track under the mouse, if there is one
-- Returns true when nvk_SEARCH was started.
function SL.Launch(opts)
    local command = reaper.NamedCommandLookup(SL.config.search_command)
    if not command or command == 0 then
        reaper.MB('nvk_SEARCH was not found. Install nvk_SEARCH 2 from ReaPack ' ..
            '(https://nvk.tools/index.xml).', 'SearchLauncher', 0)
        return false
    end

    if opts.mouse_track then
        local track = SL.TrackUnderMouse()
        if track then SL.TargetTrack(track) end
    end

    if opts.visual ~= nil then
        local ok, reason = SL.SetVisual(opts.visual)
        if not ok then Warn(reason) end
    end

    reaper.SetExtState('nvk_SEARCH', 'filter', opts.filter or 'all', false)
    reaper.Main_OnCommand(command, 0)
    return true
end

return SL
