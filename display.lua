-- Display object
local texts = require('texts')

local Display = {
    tb_name = 'scoreboard'
}

Display.valid_fonts = T{
    'fixedsys',
    'lucida console',
    'courier',
    'courier new',
    'ms mincho',
    'consolas',
    'dejavu sans mono'
}


function Display:set_position(posx, posy)
    self.text:pos(posx, posy)
end

function Display:new(settings, db)
    -- All state lives on the instance, not on the Display class table.
    local repr = setmetatable({db = db, settings = settings, shown = false}, self)
    self.__index = self

    repr.text = texts.new(settings.display, settings)

    if not repr:apply_font(settings.display.text.font) then
        windower.add_to_chat(167, 'Scoreboard: invalid font "' .. tostring(settings.display.text.font) ..
                                  '", using Courier New. Valid fonts: ' .. Display.valid_fonts:concat(', '))
        repr:apply_font('Courier New')
    end
    repr.text:size(settings.display.text.size)

    repr:refresh_visibility()

    return repr
end


-- Sets the font if it's one of the supported monospace fonts. Returns true on success.
function Display:apply_font(font)
    if type(font) ~= 'string' or not Display.valid_fonts:contains(font:lower()) then
        return false
    end
    self.text:font(font, 'consolas', 'courier new', 'monospace')
    return true
end


function Display:apply_bg_alpha(alpha)
    self.text:bg_alpha(alpha)
end


-- User toggle: remembers the choice in settings and applies it.
function Display:visibility(v)
    self.settings.visible = v
    self.settings:save()
    self:refresh_visibility()
end


-- Shows the board only when the user wants it AND a character is logged in.
-- Never touches the saved setting, so loading the addon at the login screen
-- no longer turns the scoreboard off permanently.
function Display:refresh_visibility(logged_in)
    if logged_in == nil then
        local info = windower.ffxi.get_info()
        logged_in = info and info.logged_in
    end

    self.shown = (self.settings.visible and logged_in) and true or false
    if self.shown then
        self.text:show()
    else
        self.text:hide()
    end
end


function Display:report_filters()
    local mob_str
    local filters = self.db:get_filters()

    if filters:empty() then
        mob_str = "Scoreboard filters: None (Displaying damage for all mobs)"
    else
        mob_str = "Scoreboard filters: " .. filters:concat(', ')
    end
    windower.add_to_chat(55, mob_str)

end


-- Returns the string for the scoreboard header with updated info
-- about current mob filtering and whether or not time is currently
-- contributing to the DPS value.
function Display:build_scoreboard_header()
    local mob_filter_str
    local filters = self.db:get_filters()

    if filters:empty() then
        mob_filter_str = 'All'
    else
        mob_filter_str = table.concat(filters, ', ')
    end

    local labels
    if self.db:empty() then
        labels = '\n'
    else
        labels = '%32s%7s%9s\n':format('Tot', 'Pct', 'DPS')
    end

    local dps_status
    if dps_clock:is_active() then
        dps_status = 'Active'
    else
        dps_status = 'Paused'
    end

    local dps_clock_str = ''
    if dps_clock:is_active() or dps_clock.clock > 1 then
        dps_clock_str = ' (%s)':format(dps_clock:to_string())
    end

    local dps_chunk = 'DPS: %s%s':format(dps_status, dps_clock_str)

    return '%s%s\nMobs: %-9s\n%s':format(dps_chunk, ' ':rep(29 - dps_chunk:len()) .. '//sb help', mob_filter_str, labels)
end


-- Returns following two element pair:
-- 1) array of {player, damage} pairs, highest damage first
-- 2) integer containing the total damage done
function Display:get_sorted_player_damage()
    -- In order to sort by damage, we have to first add it all up into a table
    -- and then build a table of sortable 2-tuples and then finally we can sort...
    local player_total_dmg = T{}

    if self.db:empty() then
        return T{}, 0
    end

    -- db:iter() already skips mobs that don't match the active filters
    for _, players in self.db:iter() do
        for player_name, player in pairs(players) do
            player_total_dmg[player_name] = (player_total_dmg[player_name] or 0) + player.damage
        end
    end

    local sortable = T{}
    local total_damage = 0
    for player, damage in pairs(player_total_dmg) do
        total_damage = total_damage + damage
        sortable:append({player, damage})
    end

    table.sort(sortable, function(a, b)
        return a[2] > b[2]
    end)

    return sortable, total_damage
end


local function format_percent(damage, total)
    if total > 0 then
        return '(%.1f%%)':format(100 * damage / total)
    end
    return '(0%)'
end


-- Updates the main display with current filter/damage/dps status
function Display:update()
    if not self.shown then
        -- no need build a display while it's hidden
        return
    end

    if self.db:empty() then
        self:reset()
        return
    end
    local damage_table, total_damage = self:get_sorted_player_damage()

    local display_table = T{}
    -- ipairs: damage_table is sorted, and pairs() doesn't promise to keep that order
    for i, v in ipairs(damage_table) do
        if i > self.settings.numplayers then
            break
        end

        local dps
        if dps_clock.clock == 0 then
            dps = "N/A"
        else
            dps = '%.2f':format(math.round(v[2] / dps_clock.clock, 2))
        end

        display_table:append('%-25s%7.0f%8s %7s':format(v[1], v[2], format_percent(v[2], total_damage), dps))
    end

    -- total_damage already includes players beyond the NumPlayers cut-off
    if self.settings.showallidps and dps_clock.clock > 0 then
        display_table:append('-':rep(17))
        display_table:append('Alli DPS: ' .. '%7.1f':format(total_damage / dps_clock.clock))
    end

    self.text:text(self:build_scoreboard_header() .. table.concat(display_table, '\n'))
end


local function build_input_command(chatmode, tell_target)
    local input_cmd = 'input '
    if chatmode then
        input_cmd = input_cmd .. '/' .. chatmode .. ' '
        if tell_target then
            input_cmd = input_cmd .. tell_target .. ' '
        end
    end

    return input_cmd
end

-- Takes a table of elements to be wrapped across multiple lines and returns
-- a table of strings, each of which fits within one FFXI line.
local function wrap_elements(elements, header, alt, sep)
    local max_line_length = 120 -- game constant
    if not sep then
        sep = ', '
    end

    local lines = T{}
    local current_line = nil
    local line_length

    local i = 1
    if not alt then
        while i <= #elements do
            if not current_line then
                current_line = T{}
                line_length = header:len()
                lines:append(current_line)
            end

            local new_line_length = line_length + elements[i]:len() + sep:len()
            if new_line_length > max_line_length then
                current_line = T{}
                lines:append(current_line)
                new_line_length = elements[i]:len() + sep:len()
            end

            current_line:append(elements[i])
            line_length = new_line_length
            i = i + 1
        end
        local baked_lines = lines:map(function (ls) return ls:concat(sep) end)
        if header:len() > 0 and #baked_lines > 0 then
            baked_lines[1] = header .. baked_lines[1]
        end
        return baked_lines
    else
        local header_line = T{}
        header_line:append(header)
        lines:append(header_line)
        while i <= #elements do
            current_line = T{}
            lines:append(current_line)
            current_line:append(elements[i])
            i = i + 1
        end
        local baked_lines = lines:map(function (ls) return ls:concat(' ') end)
        return baked_lines
    end
end


local function slow_output(chatprefix, lines)
    if #lines == 0 then
        return
    end
    -- this is funky but if we don't wait like this, the lines will spew too fast and error
    windower.send_command(lines:map(function (l) return chatprefix .. l end):concat('; wait 1.2 ; '))
end


function Display:report_summary (chatmode, tell_target)
    local damage_table, total_damage = self:get_sorted_player_damage()

    if #damage_table == 0 or total_damage <= 0 then
        sb_output('No damage to report yet.')
        return
    end

    local elements = T{}
    for _, v in ipairs(damage_table) do
        elements:append('%s %.0f(%.1f%%)':format(v[1], v[2], 100 * v[2]/total_damage))
    end

    -- Send the report to the specified chatmode
    slow_output(build_input_command(chatmode, tell_target),
                wrap_elements(elements, 'Damage: ', self.settings.oneperline))
end

-- This is a table of the line aggregators and related utilities
Display.stat_summaries = {}


Display.stat_summaries._format_title = function (msg)
        local line_length = 40
        local msg_length  = msg:len()
        local border_len = math.floor(line_length / 2 - msg_length / 2)

        return ' ':rep(border_len) .. msg .. ' ':rep(border_len)
    end


-- Returns the stat lines for one stat, best first, skipping players with no samples.
-- Each line is '<name padded> <value>'.
local function stat_lines(stats, options)
    local rows = T{}
    for name, pair in pairs(stats) do
        if pair[2] > 0 then
            local line
            if options.category == 'range' then
                line = '%-20s %d min   %d max':format(name, pair[1], pair[2])
            elseif options.percent then
                line = '%-20s %.2f%% (%d sample%s)':format(name, 100 * pair[1], pair[2],
                                                            pair[2] == 1 and '' or 's')
            else
                line = '%-20s %d (%ds)':format(name, pair[1], pair[2])
            end
            -- sort ranges by max, everything else by the value itself
            rows:append({options.category == 'range' and pair[2] or pair[1], line})
        end
    end
    table.sort(rows, function(a, b) return a[1] > b[1] end)
    return rows:map(function (r) return r[2] end)
end


local function print_stat(stats, filters, options)
    local lines = stat_lines(stats, options)
    if #lines > 0 then
        sb_output(Display.stat_summaries._format_title('-= '..options.name..' (' .. filters .. ') =-'))
        sb_output(lines)
    else
        sb_output('No ' .. options.name .. ' data yet (' .. filters .. ').')
    end
end

Display.stat_summaries['range']   = print_stat
Display.stat_summaries['average'] = print_stat


function Display:filter_string()
    local filters = self.db:get_filters()
    if filters:empty() then
        return 'All mobs'
    end
    return filters:concat(', ')
end


function Display:show_stat(stat, player_filter)
    local options = Display.stat_summaries._all_stats[stat]
    if not options then
        return
    end
    local stats = self.db:query_stat(stat, player_filter)
    Display.stat_summaries[options.category](stats, self:filter_string(), options)
end


-- TODO: This needs to be factored somehow to take better advantage of similar
--       code already written for reporting and stat queries.
Display.stat_summaries._all_stats = T{
    ['acc']        = {percent=true,  category="average", name='Accuracy'},
    ['racc']       = {percent=true,  category="average", name='Ranged Accuracy'},
    ['crit']       = {percent=true,  category="average", name='Melee Crit. Rate'},
    ['rcrit']      = {percent=true,  category="average", name='Ranged Crit. Rate'},
    ['wsavg']      = {percent=false, category="average", name='WS Average'},
    ['wsacc']      = {percent=true,  category="average", name='WS Accuracy'},
    ['mavg']       = {percent=false, category="average", name='Melee Non-Crit. Avg. Damage'},
    ['mrange']     = {percent=false, category="range",   name='Melee Non-Crit. Range'},
    ['critavg']    = {percent=false, category="average", name='Melee Crit. Avg. Damage'},
    ['critrange']  = {percent=false, category="range",   name='Melee Crit. Range'},
    ['ravg']       = {percent=false, category="average", name='Ranged Non-Crit. Avg. Damage'},
    ['rrange']     = {percent=false, category="range",   name='Ranged Non-Crit. Range'},
    ['rcritavg']   = {percent=false, category="average", name='Ranged Crit. Avg. Damage'},
    ['rcritrange'] = {percent=false, category="range",   name='Ranged Crit. Range'},}


function Display:report_stat(stat, args)
    local options = Display.stat_summaries._all_stats[stat]
    if not options then
        return
    end

    local stats = self.db:query_stat(stat, args.player)

    local elements = T{}
    local header   = options.name .. ': '
    for name, stat_pair in pairs(stats) do
        if stat_pair[2] > 0 then
            if options.category == 'range' then
                elements:append({stat_pair[2], ('%s %d~%d'):format(name, stat_pair[1], stat_pair[2])})
            elseif options.percent then
                elements:append({stat_pair[1], ('%s %.2f%% (%ds)'):format(name, stat_pair[1] * 100, stat_pair[2])})
            else
                elements:append({stat_pair[1], ('%s %d (%ds)'):format(name, stat_pair[1], stat_pair[2])})
            end
        end
    end

    if #elements == 0 then
        sb_output('No ' .. options.name .. ' data to report yet.')
        return
    end

    table.sort(elements, function(a, b)
        return a[1] > b[1]
    end)

    -- Send the report to the specified chatmode
    local wrapped = wrap_elements(elements:slice(1, self.settings.numplayers):map(function (p) return p[2] end), header, self.settings.oneperline)
    slow_output(build_input_command(args.chatmode, args.telltarget), wrapped)
end


-- Plain-text dump of the current parse, used by //sb save.
function Display:build_parse_text()
    local out = T{}
    out:append('Scoreboard v' .. _addon.version .. ' parse - ' .. os.date('%Y-%m-%d %H:%M'))
    out:append('Mobs: ' .. self:filter_string())
    out:append('DPS clock: ' .. dps_clock:to_string())
    out:append('')

    local damage_table, total_damage = self:get_sorted_player_damage()
    out:append('%-25s%9s%9s%9s':format('Damage', 'Total', 'Pct', 'DPS'))
    for _, v in ipairs(damage_table) do
        local dps = dps_clock.clock > 0 and '%.2f':format(v[2] / dps_clock.clock) or 'N/A'
        out:append('%-25s%9.0f%9s%9s':format(v[1], v[2], format_percent(v[2], total_damage), dps))
    end
    out:append('%-25s%9.0f':format('Total', total_damage))

    for _, stat in ipairs(self.db.player_stat_fields) do
        local options = Display.stat_summaries._all_stats[stat]
        local lines = stat_lines(self.db:query_stat(stat), options)
        if #lines > 0 then
            out:append('')
            out:append('-= ' .. options.name .. ' =-')
            out:extend(lines)
        end
    end

    return out:concat('\n') .. '\n'
end


function Display:reset()
    -- the number of spaces here was counted to keep the table width
    -- consistent even when there's no data being displayed
    self.text:text(self:build_scoreboard_header() ..
                      'Waiting for results...' ..
                      ' ':rep(17))
end


return Display

--[[
Copyright © 2013-2014, Jerry Hebert
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above copyright
      notice, this list of conditions and the following disclaimer in the
      documentation and/or other materials provided with the distribution.
    * Neither the name of Scoreboard nor the
      names of its contributors may be used to endorse or promote products
      derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL JERRY HEBERT BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
]]
