-- Checks for SearchLauncher: the settings file edit, the track under the
-- mouse and what is handed to nvk_SEARCH. REAPER is mocked.
-- Usage (absolute path):
--   lua "$(pwd)/dev/run_searchlauncher_test.lua"
local root = arg[0]:match('^(.*)[\\/]dev[\\/][^\\/]*$')
if not root then error('Run with an absolute path to this file') end
local dir = root .. '/SearchLauncher/'

local failures = 0
local function Check(cond, msg)
    if not cond then
        failures = failures + 1
        print('FAIL: ' .. msg)
    end
end

-- Same layout as a real nvk_SEARCH_cfg: tabs, CRLF, visualfx_* neighbours
local function Settings(value)
    return table.concat({
        'return {', '\tconfig = {', '\t\tFILTER = "vst",',
        '\t\tpersistent_mode = false,', '\t\tversion = "2.2.2",',
        '\t\tvisualfx = ' .. value .. ',',
        '\t\tvisualfx_capture_graphical_jsfx = true,',
        '\t\tvisualfx_columns = 3,', '\t\tvisualfx_layout = "tiles"', '\t},',
        '\ttags = {', '\t\t{', '\t\t\tresults = {',
        '\t\t\t\t["VST3:visualfx = true (Nobody)"]=true', '\t\t\t}', '\t\t}',
        '\t}', '}', '',
    }, '\r\n')
end

local state = {ext = {}, commands = {}, console = '', boxes = 0,
    mouse = {track = nil, info = ''}, selected = nil, lookup = 4242}
reaper = {
    GetResourcePath = function() return '/nowhere' end,
    APIExists = function() return true end,
    GetMousePosition = function() return 10, 20 end,
    GetThingFromPoint = function() return state.mouse.track, state.mouse.info end,
    SetOnlyTrackSelected = function(track) state.selected = track end,
    Main_OnCommand = function(id) state.commands[#state.commands + 1] = id end,
    NamedCommandLookup = function() return state.lookup end,
    SetExtState = function(section, key, value)
        state.ext[section .. '/' .. key] = value
    end,
    ShowConsoleMsg = function(msg) state.console = state.console .. msg end,
    MB = function() state.boxes = state.boxes + 1 end,
}

local SL = dofile(dir .. 'SearchLauncher_lib.lua')

-- Text edit
local text, status = SL.SetVisualInText(Settings('true'), false)
Check(status == 'changed', 'true -> false reports changed')
Check(text:find('\t\tvisualfx = false,\r\n', 1, true), 'line now says false')
Check(text:find('visualfx_capture_graphical_jsfx = true', 1, true),
    'visualfx_capture_graphical_jsfx is untouched')
Check(#text == #Settings('true') + 1, 'nothing else changed length')
Check(select(2, text:gsub('\r\n', '')) == select(2, Settings('true'):gsub('\r\n', '')),
    'CRLF line endings are kept')

text, status = SL.SetVisualInText(Settings('false'), true)
Check(status == 'changed' and text:find('\t\tvisualfx = true,', 1, true),
    'false -> true')
text, status = SL.SetVisualInText(Settings('true'), true)
Check(status == 'same' and text == Settings('true'), 'same value leaves the text alone')

-- A plug-in named like the key is a second match: refuse rather than guess
local twice = Settings('true'):gsub('%["VST3:visualfx = true %(Nobody%)"%]=true',
    'visualfx = true')
text, status = SL.SetVisualInText(twice, false)
Check(status == 'missing' and text == twice, 'two matches are refused')
text, status = SL.SetVisualInText('return { config = { visualfx_columns = 3 } }', false)
Check(status == 'missing', 'no bare key is reported as missing')
text, status = SL.SetVisualInText('return { config = { visualfx = 1 } }', false)
Check(status == 'missing', 'a non-boolean value is refused')
-- The quoted plug-in name in the fixture must not count as a match
Check(select(2, SL.SetVisualInText(Settings('true'), false)) == 'changed',
    'a key inside a quoted name with a prefix is not matched')

-- File edit
local path = os.tmpname()
SL.config.settings_path = path
local function WriteFile(content)
    local f = assert(io.open(path, 'wb')); f:write(content); f:close()
end
local function ReadFile()
    local f = assert(io.open(path, 'rb')); local c = f:read('a'); f:close(); return c
end

WriteFile(Settings('true'))
local ok, reason = SL.SetVisual(false)
Check(ok and ReadFile() == Settings('false'), 'file is rewritten to false')
Check(load(ReadFile(), 'cfg', 't', {}) ~= nil, 'the rewritten file still loads')
ok = SL.SetVisual(true)
Check(ok and ReadFile() == Settings('true'), 'and back to true, byte for byte')

WriteFile('return { config = { } }')
ok, reason = SL.SetVisual(true)
Check(not ok and reason:find('no "visualfx', 1, true), 'missing key gives a reason')
Check(ReadFile() == 'return { config = { } }', 'and the file is left alone')

SL.config.settings_path = path .. '.absent'
ok, reason = SL.SetVisual(true)
Check(not ok and reason:find('not found', 1, true), 'missing file gives a reason')
SL.config.settings_path = path

-- Track under the mouse
state.mouse = {track = 'TRACK1', info = 'tcp.name'}
Check(SL.TrackUnderMouse() == 'TRACK1', 'track panel counts')
state.mouse = {track = 'TRACK1', info = 'mcp.fxlist'}
Check(SL.TrackUnderMouse() == 'TRACK1', 'mixer strip counts')
state.mouse = {track = 'TRACK1', info = 'arrange'}
Check(SL.TrackUnderMouse() == nil, 'arrange view does not count')
state.mouse = {track = nil, info = ''}
Check(SL.TrackUnderMouse() == nil, 'nothing under the mouse')

-- Launch: FX with images on the track under the mouse
WriteFile(Settings('false'))
state.commands, state.selected = {}, nil
state.mouse = {track = 'TRACK2', info = 'tcp'}
Check(SL.Launch({filter = 'fx', visual = true, mouse_track = true}), 'launch returns true')
Check(state.selected == 'TRACK2', 'track under the mouse is selected')
Check(state.commands[1] == 40914 and state.commands[2] == 4242,
    'last touched is set, then nvk_SEARCH runs')
Check(state.ext['nvk_SEARCH/filter'] == 'fx', 'filter fx is handed over')
Check(ReadFile() == Settings('true'), 'Visual FX is on in the file')

-- Launch: everything, no images, selection untouched
state.commands, state.selected = {}, 'KEEP'
Check(SL.Launch({filter = 'all', visual = false}), 'second launch returns true')
Check(state.selected == 'KEEP' and #state.commands == 1 and state.commands[1] == 4242,
    'no track is retargeted')
Check(state.ext['nvk_SEARCH/filter'] == 'all', 'filter all is handed over')
Check(ReadFile() == Settings('false'), 'Visual FX is off in the file')

-- Launch still happens when the settings cannot be edited, with one note
SL.config.settings_path = path .. '.absent'
state.commands, state.console = {}, ''
SL.Launch({filter = 'all', visual = false})
SL.Launch({filter = 'all', visual = false})
Check(#state.commands == 2, 'nvk_SEARCH still opens without the settings file')
Check(select(2, state.console:gsub('SearchLauncher:', '')) == 1, 'the note is shown once')

-- nvk_SEARCH not installed
state.lookup, state.commands = 0, {}
Check(SL.Launch({filter = 'all'}) == false and state.boxes == 1 and #state.commands == 0,
    'a missing nvk_SEARCH is reported and nothing runs')

os.remove(path)
if failures == 0 then
    print('SearchLauncher: all checks passed')
else
    print(failures .. ' check(s) failed')
    os.exit(1)
end
