-- Scoreboard addon for Windower4. See readme.txt for a complete description.

_addon.name = 'Scoreboard'
_addon.author = 'Suji'
_addon.version = '1.16'
_addon.commands = {'sb', 'scoreboard'}

require('tables')
require('strings')
require('maths')
require('logger')
require('actions')
local file = require('files')
config = require('config')

local Display = require('display')
local display
dps_clock = require('dpsclock'):new() -- global for now
dps_db    = require('damagedb'):new() -- global for now

-------------------------------------------------------

-- Conventional settings layout
local default_settings = {}
default_settings.numplayers = 8
default_settings.sbcolor = 204
default_settings.showallidps = true
default_settings.resetfilters = true
default_settings.visible = true
default_settings.showfellow = true
default_settings.UpdateFrequency = 0.5
default_settings.combinepets = true
default_settings.oneperline = false
default_settings.compactsc = false
default_settings.creditpetdamagetoowner = false

default_settings.display = {}
default_settings.display.pos = {}
default_settings.display.pos.x = 500
default_settings.display.pos.y = 100

default_settings.display.bg = {}
default_settings.display.bg.alpha = 200
default_settings.display.bg.red = 0
default_settings.display.bg.green = 0
default_settings.display.bg.blue = 0

default_settings.display.text = {}
default_settings.display.text.size = 10
default_settings.display.text.font = 'Courier New'
default_settings.display.text.fonts = {}
default_settings.display.text.alpha = 255
default_settings.display.text.red = 255
default_settings.display.text.green = 255
default_settings.display.text.blue = 255

settings = config.load(default_settings)

-- Add-effect message IDs that mean the damage came from a skillchain.
local skillchain_messages = S{
    196, 223, 288, 289, 290, 291, 292, 293, 294, 295, 296, 297, 298, 299,
    300, 301, 302, 385, 386, 387, 388, 389, 390, 391, 392, 393, 394, 395,
    396, 397, 398, 732, 767, 768, 769, 770,
}

-- Ranged non-crit hit message IDs (157 = Barrage).
local ranged_hit_messages = S{157, 352, 576, 577}

-- Accepts msg as a string or a table
function sb_output(msg)
    local prefix = 'SB: '
    local color  = settings['sbcolor']

    if type(msg) == 'table' then
        for _, line in ipairs(msg) do
            windower.add_to_chat(color, prefix .. line)
        end
    else
        windower.add_to_chat(color, prefix .. msg)
    end
end

-- On/off settings changed with //sb set <flag> true|false.
-- Key is the lowercase settings key, value is the display name.
local boolean_settings = {
    combinepets            = 'CombinePets',
    showallidps            = 'ShowAlliDPS',
    resetfilters           = 'ResetFilters',
    showfellow             = 'ShowFellow',
    oneperline             = 'OnePerLine',
    compactsc              = 'CompactSC',
    creditpetdamagetoowner = 'CreditPetDamageToOwner',
}

-- Parses a whole number in [min, max]; returns nil when invalid.
local function parse_int(str, min, max)
    local n = tonumber(str)
    if not n or n ~= math.floor(n) or n < min or n > max then
        return nil
    end
    return n
end

local function is_player_name(str)
    return str ~= nil and str:match('^[a-zA-Z]+$') ~= nil
end

-- Handle addon args
windower.register_event('addon command', function()
    local chatmodes = S{'s', 'l', 'l2', 'p', 't', 'say', 'linkshell', 'linkshell2', 'party', 'tell', 'echo'}
    local tellmodes = S{'t', 'tell'}

    return function(command, ...)
        command = (command or 'help'):lower()
        local params = {...}

        if command == 'help' then
            sb_output('Scoreboard v' .. _addon.version .. '. Author: Suji')
            sb_output('sb help : Shows help message')
            sb_output('sb pos <x> <y> : Positions the scoreboard')
            sb_output('sb reset : Resets damage')
            sb_output('sb report [<target>] : Reports damage. Can take standard chatmode target options.')
            sb_output('sb reportstat <stat> [<player>] [<target>] : Reports the given stat. Can take standard chatmode target options. Ex: //sb rs acc p')
            sb_output('  Valid chatmode targets are: ' .. chatmodes:concat(', '))
            sb_output('sb filter show : Shows current filter settings')
            sb_output('sb filter add <mob1> <mob2> ... : Adds mob patterns to the filter (substrings ok)')
            sb_output('sb filter clear : Clears mob filter')
            sb_output('sb visible : Toggles scoreboard visibility')
            sb_output('sb stat <stat> [<player>] : Shows specific damage stats. Respects filters. If player isn\'t specified, stats for everyone are displayed.')
            sb_output('  Valid stats are: '..dps_db.player_stat_fields:tostring():stripchars('{}"'))
            sb_output('sb save [<filename>] : Saves the current parse to data/parses/')
            sb_output('sb set <flag> <value> : Sets configuration variables')
            sb_output('  Valid flags are: CombinePets, NumPlayers, BGTransparency, Font, SBColor, ShowAlliDPS, ResetFilters, ShowFellow, OnePerLine, CompactSC, CreditPetDamageToOwner')
        elseif command == 'pos' then
            local posx, posy = tonumber(params[1]), tonumber(params[2])
            if not posx or not posy then
                error('Usage: //sb pos <x> <y>')
                return
            end
            settings.display.pos.x = posx
            settings.display.pos.y = posy
            config.save(settings)
            display:set_position(posx, posy)
        elseif command == 'set' then
            if not params[2] then
                error('Usage: //sb set <flag> <value>. See //sb help')
                return
            end

            local setting = params[1]:lower()
            local value   = params[2]

            if boolean_settings[setting] then
                local label = boolean_settings[setting]
                if value:lower() == 'true' then
                    settings[setting] = true
                elseif value:lower() == 'false' then
                    settings[setting] = false
                else
                    error("Invalid value for '" .. label .. "'. Must be true or false.")
                    return
                end
                settings:save()
                display:update()
                sb_output("Setting '" .. label .. "' set to " .. tostring(settings[setting]))
            elseif setting == 'numplayers' then
                local n = parse_int(value, 1, 64)
                if not n then
                    error("Invalid value for 'NumPlayers'. Must be a whole number from 1 to 64.")
                    return
                end
                settings.numplayers = n
                settings:save()
                display:update()
                sb_output("Setting 'NumPlayers' set to " .. settings.numplayers)
            elseif setting == 'bgtransparency' then
                local n = parse_int(value, 0, 255)
                if not n then
                    error("Invalid value for 'BGTransparency'. Must be a whole number from 0 to 255.")
                    return
                end
                settings.display.bg.alpha = n
                settings:save()
                display:apply_bg_alpha(n)
                sb_output("Setting 'BGTransparency' set to " .. settings.display.bg.alpha)
            elseif setting == 'font' then
                -- Font names can contain spaces ("Courier New"), so join the rest of the args.
                local font = table.concat(params, ' ', 2)
                if not display:apply_font(font) then
                    error("Invalid font '" .. font .. "'. Valid fonts: " .. Display.valid_fonts:concat(', '))
                    return
                end
                settings.display.text.font = font
                settings:save()
                sb_output("Setting 'Font' set to " .. settings.display.text.font)
            elseif setting == 'sbcolor' then
                local n = parse_int(value, 0, 511)
                if not n then
                    error("Invalid value for 'SBColor'. Must be a whole number from 0 to 511.")
                    return
                end
                settings.sbcolor = n
                settings:save()
                sb_output("Setting 'SBColor' set to " .. settings.sbcolor)
            else
                error("Unknown setting '" .. params[1] .. "'. See //sb help")
            end
        elseif command == 'reset' then
            reset()
        elseif command == 'report' then
            local arg = params[1]
            local arg2 = params[2]

            if arg then
                if chatmodes:contains(arg) then
                    if tellmodes:contains(arg) then
                        if not arg2 then
                            error('Invalid argument for report t: Please include player target name.')
                            return
                        elseif not is_player_name(arg2) then
                            error('Invalid argument for report t: ' .. arg2)
                            return
                        end
                    end
                else
                    error('Invalid parameter passed to report: ' .. arg)
                    return
                end
            end

            display:report_summary(arg, arg2)

        elseif command == 'visible' then
            display:visibility(not settings.visible)
            display:update()

        elseif command == 'filter' then
            local subcmd
            if params[1] then
                subcmd = params[1]:lower()
            else
                error('Invalid option to //sb filter. See //sb help')
                return
            end

            if subcmd == 'add' then
                if not params[2] then
                    error('Usage: //sb filter add <mob1> <mob2> ...')
                    return
                end
                for i=2, #params do
                    local ok, err = dps_db:add_filter(params[i])
                    if not ok then
                        error('Invalid filter pattern "' .. params[i] .. '": ' .. tostring(err))
                    end
                end
                display:update()
            elseif subcmd == 'clear' then
                dps_db:clear_filters()
                display:update()
            elseif subcmd == 'show' then
                display:report_filters()
            else
                error('Invalid argument to //sb filter')
            end
        elseif command == 'stat' then
            if not params[1] or not dps_db.player_stat_fields:contains(params[1]:lower()) then
                error('Must pass a stat specifier to //sb stat. Valid arguments: ' ..
                      dps_db.player_stat_fields:tostring():stripchars('{}"'))
            else
                local stat = params[1]:lower()
                local player = params[2]
                display:show_stat(stat, player)
            end
        elseif command == 'reportstat' or command == 'rs' then
            if not params[1] or not dps_db.player_stat_fields:contains(params[1]:lower()) then
                error('Must pass a stat specifier to //sb reportstat. Valid arguments: ' ..
                      dps_db.player_stat_fields:tostring():stripchars('{}"'))
                return
            end

            local stat = params[1]:lower()
            local arg2 = params[2] -- either a player name or a chatmode
            local arg3 = params[3] -- can only be a chatmode

            -- The below logic is obviously bugged if there happens to be a player named "say",
            -- "party", "linkshell" etc but I don't care enough to account for those people!

            local player, chatmode, telltarget
            if chatmodes:contains(arg2) then
                -- Arg2 is a chatmode so we assume this is a 3-arg version (no player specified)
                chatmode, telltarget = arg2, arg3
            else
                -- Arg2 is not a chatmode, so we assume it's a player name and then see
                -- if arg3 looks like an optional chatmode.
                if arg2 and not is_player_name(arg2) then
                    error('Invalid player name for reportstat: ' .. arg2)
                    return
                end

                if arg3 and not chatmodes:contains(arg3) then
                    error('Invalid argument for reportstat ' .. arg3 .. ', must be a valid chatmode.')
                    return
                end
                player, chatmode, telltarget = arg2, arg3, params[4]
            end

            -- The tell target ends up inside a windower.send_command string, so it
            -- must be a plain name (no spaces or ';' that could chain extra commands).
            if tellmodes:contains(chatmode) and not is_player_name(telltarget) then
                error('Invalid argument for reportstat t: Please include a valid player target name.')
                return
            end

            display:report_stat(stat, {player = player, chatmode = chatmode, telltarget = telltarget})
        elseif command == 'save' then
            if params[1] then
                if not params[1]:match('^[%w_%-%.]+$') then
                    error("Invalid filename: " .. params[1] .. " (letters, digits, '_', '-' and '.' only)")
                    return
                end
                save(params[1])
            else
                save()
            end
        else
            error('Unrecognized command. See //sb help')
        end
    end
end())

local months = {
    'jan', 'feb', 'mar', 'apr',
    'may', 'jun', 'jul', 'aug',
    'sep', 'oct', 'nov', 'dec'
}


-- Writes the current parse (damage summary plus every stat) to data/parses/.
function save(filename)
    if dps_db:empty() then
        sb_output('Nothing to save yet.')
        return
    end

    if not filename then
        local date = os.date("*t", os.time())
        filename = string.format("sb_%s-%d-%d-%d-%02d.txt",
                                  months[date.month],
                                  date.day,
                                  date.year,
                                  date.hour,
                                  date.min)
    end

    -- Never overwrite an existing parse: name.txt -> name.1.txt -> name.2.txt ...
    local base, ext = filename:match('^(.*)(%.[^%.]+)$')
    if not base then base, ext = filename, '' end
    local parse = file.new('data/parses/' .. filename)
    local dup = 1
    while parse:exists() do
        parse = file.new('data/parses/' .. base .. '.' .. dup .. ext)
        dup = dup + 1
    end

    parse:write(display:build_parse_text())
    sb_output('Parse saved to ' .. parse.path)
end


-- Resets application state
function reset()
    if settings.resetfilters then
        dps_db:clear_filters()
    end
    display:reset()
    dps_clock:reset()
    dps_db:reset()
end


display = Display:new(settings, dps_db)


-- Returns the player's pet mob (or nil).
local function get_own_pet(player)
    local player_mob = windower.ffxi.get_mob_by_id(player.id)
    if player_mob and player_mob.pet_index then
        return windower.ffxi.get_mob_by_index(player_mob.pet_index)
    end
end

-- True while you, your pet, or anyone in your alliance (or their pet) is engaged.
-- Drives the DPS clock, so support jobs hanging back still get a running clock.
local function in_battle()
    local player = windower.ffxi.get_player()
    if not player then
        return false
    end
    if player.in_combat then
        return true
    end
    local pet = get_own_pet(player)
    if pet ~= nil and pet.status == 1 then
        return true
    end

    for _, member in pairs(windower.ffxi.get_party()) do
        if type(member) == 'table' and member.mob then
            if member.mob.status == 1 then
                return true
            end
            if member.mob.pet_index and member.mob.pet_index > 0 then
                local member_pet = windower.ffxi.get_mob_by_index(member.mob.pet_index)
                if member_pet and member_pet.status == 1 then
                    return true
                end
            end
        end
    end
    return false
end


-- Keep updates flowing
local function update_dps_clock()
    if in_battle() then
        dps_clock:advance()
    else
        dps_clock:pause()
    end

    display:update()
end


-- Returns all mob IDs for anyone in your alliance, including their pets.
function get_ally_mob_ids()
    local allies = T{}
    local party = windower.ffxi.get_party()

    for _, member in pairs(party) do
        if type(member) == 'table' and member.mob then
            allies:append(member.mob.id)
            if member.mob.pet_index and member.mob.pet_index > 0 then
                local pet = windower.ffxi.get_mob_by_index(member.mob.pet_index)
                if pet then
                    allies:append(pet.id)
                end
            end
        end
    end

    if settings.showfellow then
        local fellow = windower.ffxi.get_mob_by_target("ft")
        if fellow ~= nil then
            allies:append(fellow.id)
        end
    end

    return allies
end


-- Returns true if is someone (or a pet of someone) in your alliance.
function mob_is_ally(mob_id)
    -- get zone-local ids of all allies and their pets
    return get_ally_mob_ids():contains(mob_id)
end


-- Credits the HP change described by an effect (main/add/spike) to `actor` against `mob`.
-- `subject` is whose HP changed ('target' = the mob was hit, 'actor' = the mob took
-- spike damage). HP the mob gained counts as negative damage.
local function add_hp_effect(mob, actor, effect, subject)
    if effect and effect.conclusion and effect.conclusion.subject == subject
       and T(effect.conclusion.objects):contains('HP') and effect.param ~= 0 then
        local healed = (subject == 'target' and effect.conclusion.verb == 'gains')
                    or (subject == 'actor'  and effect.conclusion.verb ~= 'loses')
        dps_db:add_damage(mob, actor, (healed and -1 or 1) * effect.param)
    end
end


function action_handler(raw_actionpacket)
    -- Always parse: alliance damage counts even when you're not engaged yourself
    -- (e.g. healing or supporting from the back line).
    if not windower.ffxi.get_player() then
        return
    end

    local actionpacket = ActionPacket.new(raw_actionpacket)

    -- Build the ally list once per packet instead of twice per sub-action.
    local allies = S(get_ally_mob_ids())
    local actor_is_ally = allies:contains(actionpacket.raw.actor_id)

    -- Resolved lazily: most packets (mob vs. non-ally) never need it.
    local actor_name
    local function get_actor_name()
        actor_name = actor_name or create_mob_name(actionpacket)
        return actor_name
    end

    for target in actionpacket:get_targets() do
        local target_is_ally = allies:contains(target.raw.id)

        for subactionpacket in target:get_actions() do
            if actor_is_ally and not target_is_ally then
                -- Ignore actions within the alliance, but parse all alliance-outwards or outwards-alliance packets.
                local mob   = target:get_name()
                local main  = subactionpacket:get_basic_info()
                local add   = subactionpacket:get_add_effect()
                local spike = subactionpacket:get_spike_effect()
                local msg   = main.message_id

                if msg == 1 then
                    dps_db:add_m_hit(mob, get_actor_name(), main.param)
                elseif msg == 67 then
                    dps_db:add_m_crit(mob, get_actor_name(), main.param)
                elseif msg == 15 or msg == 63 then
                    dps_db:incr_misses(mob, get_actor_name())
                elseif msg == 353 then
                    dps_db:add_r_crit(mob, get_actor_name(), main.param)
                elseif ranged_hit_messages:contains(msg) then
                    dps_db:add_r_hit(mob, get_actor_name(), main.param)
                elseif msg == 354 then
                    dps_db:incr_r_misses(mob, get_actor_name())
                elseif msg == 188 then
                    dps_db:incr_ws_misses(mob, get_actor_name())
                elseif main.resource and main.resource == 'weapon_skills' and main.conclusion then
                    dps_db:add_ws_damage(mob, get_actor_name(), main.param, main.spell_id)
                -- Siren's Hysteric Assault does HP drain and falls under message_id 802
                elseif msg == 802 then
                    dps_db:add_damage(mob, get_actor_name(), main.param)
                else
                    add_hp_effect(mob, get_actor_name(), main, 'target')
                end

                if add and add.conclusion then
                    local add_actor = get_actor_name()
                    if skillchain_messages:contains(add.message_id) then
                        if settings.compactsc then
                            add_actor = string.format("SC:%s", add_actor:sub(1, 13))
                        else
                            add_actor = string.format("Skillchain (%s)", add_actor:sub(1, 3))
                        end
                    end
                    add_hp_effect(mob, add_actor, add, 'target')
                end
                add_hp_effect(mob, get_actor_name(), spike, 'target')
            elseif target_is_ally and not actor_is_ally then
                -- Enemy hit an ally that has spikes up: credit the spike damage to the ally.
                local spike = subactionpacket:get_spike_effect()
                if spike and spike.conclusion then
                    add_hp_effect(get_actor_name(), target:get_name(), spike, 'actor')
                end
            end
        end
    end
end

ActionPacket.open_listener(action_handler)

-- Returns (owner_name, pet_name) if the packet's actor is an alliance member's pet,
-- otherwise (nil, actor_name_or_nil).
function find_pet_owner_name(actionpacket)
    local pet = windower.ffxi.get_mob_by_id(actionpacket:get_id())
    if not pet then
        -- Actor already despawned or out of memory (e.g. a released pet).
        return nil, nil
    end

    local party = windower.ffxi.get_party()
    for _, member in pairs(party) do
        if type(member) == 'table' and member.mob then
            if member.mob.pet_index and member.mob.pet_index > 0 and pet.index == member.mob.pet_index then
                return member.mob.name, pet.name
            end
        end
    end
    return nil, pet.name
end

function create_mob_name(actionpacket)
    local actor = actionpacket:get_actor_name()
    local owner, pet = find_pet_owner_name(actionpacket)
    if owner == nil or pet == nil then
        return actor
    end

    -- CreditPetDamageToOwner wins over CombinePets when both are on:
    -- it's the more specific request.
    if settings.creditpetdamagetoowner then
        return owner
    elseif settings.combinepets then
        return "Pets"
    else
        return string.sub(pet, 1, 8) .. " (" .. string.sub(owner, 1, 3) .. ")"
    end
end


-- config.register fires on load and again on every character change. Start the
-- update loop only once; previously each login stacked another copy of it.
local update_loop_started = false
config.register(settings, function(settings)
    if not update_loop_started then
        update_loop_started = true
        update_dps_clock:loop(settings.UpdateFrequency)
    end
    display:refresh_visibility()
end)

windower.register_event('login', function() display:refresh_visibility() end)
windower.register_event('logout', function() display:refresh_visibility(false) end)


--[[
Copyright (c) 2013-2014, Jerry Hebert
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
