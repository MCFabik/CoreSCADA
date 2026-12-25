-- ==========================================
-- RTU.LUA (WIRED MODEM DATA OUTPUT & REDSTONE RELAYS)
-- ==========================================

local args = { ... }
local cfg = type(args[1]) == "table" and args[1] or {}

local function trim(s)
    return tostring(s or ""):match("^%s*(.-)%s*$")
end

-- === CONFIGURATION (manual peripheral names only) ===
local FACILITY_NAME       = trim(cfg.facility) ~= "" and trim(cfg.facility) or "NUCLEAR POWER PLANT"
local UNIT_NUMBER         = trim(cfg.unit) ~= "" and trim(cfg.unit) or "1"
local REACTOR_NAME        = trim(cfg.reactor)
local MONITOR_NAME        = trim(cfg.monitor)
local RELAY_MELTDOWN_NAME = trim(cfg.relay_meltdown)
local RELAY_FAULT_NAME    = trim(cfg.relay_fault)
local MODEM_CHANNEL       = tonumber(cfg.channel) or 100
-- ====================================================

local relay_meltdown = (RELAY_MELTDOWN_NAME ~= "" and peripheral.isPresent(RELAY_MELTDOWN_NAME)) and peripheral.wrap(RELAY_MELTDOWN_NAME) or nil
local relay_fault    = (RELAY_FAULT_NAME ~= "" and peripheral.isPresent(RELAY_FAULT_NAME)) and peripheral.wrap(RELAY_FAULT_NAME) or nil

local state, data, reactor, info_window, rules_window, diag_window, log_window, mon, modem
local estop_reasons = {}
local frozen = false
local remote_triggered = false
local fire_alarm_active = false

local last_temp, temp_diff = 0, 0
local startup_timer = 0

local STATES = { READY = 1, RUNNING = 2, ESTOP = 3, UNKNOWN = 4 }
local spinner = { "|", "/", "-", "\\" }
local spinner_index = 1

local logs = { "System initialized.", "Monitoring active." }
local last_logged_state = nil
local last_sent_status = nil
local heartbeat_timer = 0

local function colored(text, fg, bg)
    term.setTextColor(fg or colors.white)
    term.setBackgroundColor(bg or colors.black)
    term.write(text)
end

local function make_section(name, x, y, w, h)
    for row = 1, h do
        term.setCursorPos(x, y + row - 1)
        local char = (row == 1 or row == h) and "\127" or " "
        colored("\127" .. string.rep(char, w - 2) .. "\127", colors.gray)
    end
    term.setCursorPos(x + 2, y)
    colored(" " .. name .. " ")
    return window.create(term.current(), x + 2, y + 2, w - 4, h - 4)
end

local function format_num(val)
    if not val then return "N/A" end
    if val >= 1000000 then
        return string.format("%.2fM", val / 1000000)
    elseif val >= 1000 then
        return string.format("%.1fk", val / 1000)
    else
        return string.format("%.1f", val)
    end
end

local function format_full_num(val)
    if not val then return "N/A" end
    local formatted = string.format("%.0f", val)
    local k
    while true do
        formatted, k = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return formatted
end

local function update_relays(is_meltdown, is_fault)
    if relay_meltdown then
        pcall(relay_meltdown.setOutput, "back", is_meltdown)
    end
    if relay_fault then
        pcall(relay_fault.setOutput, "back", is_fault)
    end
end

local function relay_side_signal(relay, side)
    if not relay then return false end
    local ok, value = pcall(function()
        if relay.getInput then
            return relay.getInput(side)
        end
        return false
    end)
    if not ok then return false end
    return value == true or (type(value) == "number" and value > 0)
end

local function adjust_burn_rate_from_relays(reactor_ref)
    if not reactor_ref then return end
    local burn_change = 0

    if relay_side_signal(relay_meltdown, "right") then
        burn_change = burn_change - 10
    end
    if relay_side_signal(relay_fault, "left") then
        burn_change = burn_change + 10
    end

    if burn_change == 0 then return end

    local current_burn = reactor_ref.getBurnRate and reactor_ref.getBurnRate() or 0
    local max_burn = reactor_ref.getMaxBurnRate and reactor_ref.getMaxBurnRate() or current_burn
    local next_burn = math.max(0, math.min(max_burn, current_burn + burn_change))

    if next_burn ~= current_burn then
        pcall(reactor_ref.setBurnRate, next_burn)
    end
end

local function find_modem()
    if modem then return modem end
    for _, name in ipairs(peripheral.getNames()) do
        if peripheral.getType(name) == "modem" then
            return peripheral.wrap(name)
        end
    end
    return nil
end

local function broadcast_status(is_active)
    modem = find_modem()
    if modem then
        pcall(function()
            modem.open(MODEM_CHANNEL)
            modem.transmit(MODEM_CHANNEL, MODEM_CHANNEL, {
                unit = UNIT_NUMBER,
                active = is_active,
                msg = is_active and "REACTOR_ON" or "REACTOR_OFF"
            })
        end)
    end
end

local function bma_listener_loop()
    modem = find_modem()
    if modem then
        pcall(modem.open, MODEM_CHANNEL)
    end
    while true do
        local _, _, channel, _, message = os.pullEvent("modem_message")
        if channel == MODEM_CHANNEL and type(message) == "table" then
            if message.msg == "FIRE_ALARM_ACTIVE" then
                fire_alarm_active = true
            elseif message.msg == "FIRE_ALARM_CLEAR" then
                fire_alarm_active = false
            end
        end
    end
end

local rules = {}
local function add_rule(name, short, fn, hidden)
    table.insert(rules, { name = name, short = short, fn = fn, hidden = hidden or false })
end

add_rule("FIRE ALARM      CLEAR", "BMA FIRE", function()
    return not fire_alarm_active, fire_alarm_active and "ALARM!" or "OK"
end, true)

add_rule("TEMPERATURE   <= 1200K", "TEMP HIGH", function()
    if not data then return false, "N/A" end
    return data.reactor_temp <= 1200, string.format("%dK", math.ceil(data.reactor_temp))
end)

add_rule("TEMP TREND    <=  50K/s", "TEMP RISE", function()
    if not data or startup_timer < 20 then return true, "STARTUP" end
    return temp_diff <= 50, string.format("+%dK", math.ceil(temp_diff))
end)

add_rule("DAMAGE        <=  10%", "DAMAGE", function()
    if not data then return false, "N/A" end
    return data.reactor_damage <= 0.10, string.format("%d%%", math.ceil(data.reactor_damage * 100))
end)

add_rule("COOLANT LEVEL >=  70%", "LOW COOLANT", function()
    if not data then return false, "N/A" end
    return data.reactor_coolant >= 0.70, string.format("%d%%", math.floor(data.reactor_coolant * 100))
end)

add_rule("WASTE LEVEL   <=  90%", "WASTE FULL", function()
    if not data then return false, "N/A" end
    return data.reactor_waste <= 0.90, string.format("%d%%", math.ceil(data.reactor_waste * 100))
end)

add_rule("FUEL LEVEL    >=  10%", "LOW FUEL", function()
    if not data then return false, "N/A" end
    return data.reactor_fuel >= 0.10, string.format("%d%%", math.ceil(data.reactor_fuel * 100))
end)

local function update_info(hw_ok)
    local prev = term.redirect(info_window)
    term.clear()

    local is_disabled = data and not data.reactor_on

    if not hw_ok or not data then
        term.setCursorPos(1, 1)
        colored("REACTOR: ", colors.white)
        colored("LOST", colors.red)
    else
        term.setCursorPos(1, 1)
        colored("REACTOR: ", colors.white)
        colored(data.reactor_on and "ON " or "OFF", data.reactor_on and colors.green or colors.red)
        colored(" | LEVER: ", colors.white)
        colored(data.lever_on and "ON " or "OFF", is_disabled and colors.gray or (data.lever_on and colors.green or colors.red))

        term.setCursorPos(1, 2)
        colored("Burn Rate: ", colors.white)
        colored(string.format("%.1f / %.1f mB/t", data.reactor_burn_rate, data.max_burn_rate), is_disabled and colors.gray or colors.blue)

        term.setCursorPos(1, 4)
        colored("STATUS: ", colors.white)
        if state == STATES.ESTOP then
            colored(remote_triggered and "EMERGENCY SHUTDOWN" or "EMERGENCY STOP", colors.red)
        elseif state == STATES.RUNNING then
            colored("RUNNING", colors.green)
        else
            colored("READY", is_disabled and colors.gray or colors.blue)
        end
    end

    local w = info_window.getSize()
    spinner_index = spinner_index % #spinner + 1
    term.setCursorPos(w, 1)
    colored(spinner[spinner_index], colors.lightGray)
    term.redirect(prev)
end

local function update_rules(hw_ok)
    local prev = term.redirect(rules_window)
    term.clear()
    local is_disabled = data and not data.reactor_on

    local display_row = 1
    for _, rule in ipairs(rules) do
        if not rule.hidden then
            term.setCursorPos(1, display_row)
            if hw_ok and data then
                local _, met, val = pcall(rule.fn)
                local val_color = is_disabled and colors.gray or (met and colors.green or colors.red)
                colored(string.format("%s (%s)", rule.name, val or "??"), val_color)
            else
                colored(rule.name .. " (NO DATA)", colors.red)
            end
            display_row = display_row + 1
        end
    end
    term.redirect(prev)
end

local function update_extensions()
    local prev = term.redirect(diag_window)
    term.clear()
    local is_disabled = data and not data.reactor_on

    if data then
        term.setCursorPos(1, 1)
        colored("Heat Cap:    ", colors.white)
        colored(data.heat_capacity and (format_num(data.heat_capacity) .. " J/K") or "N/A", is_disabled and colors.gray or colors.cyan)

        term.setCursorPos(1, 2)
        colored("Surf. Area:  ", colors.white)
        colored(data.surface_area and string.format("%.1f m2", data.surface_area) or "N/A", is_disabled and colors.gray or colors.yellow)

        term.setCursorPos(1, 3)
        colored("Boil Eff:    ", colors.white)
        colored(data.boil_efficiency and string.format("%.1f", data.boil_efficiency) or "N/A", is_disabled and colors.gray or colors.green)

        term.setCursorPos(1, 4)
        colored("Heating Rate:", colors.white)
        colored(data.heating_rate and string.format(" %s mB/t", format_full_num(data.heating_rate)) or " N/A", is_disabled and colors.gray or colors.orange)
    else
        term.setCursorPos(1, 1)
        colored("Waiting for data...", colors.yellow)
    end
    term.redirect(prev)

    if state ~= last_logged_state then
        if state == STATES.RUNNING then table.insert(logs, "Reactor STARTED")
        elseif state == STATES.ESTOP then table.insert(logs, "SCRAM: " .. (#estop_reasons > 0 and estop_reasons[1] or "MANUAL"))
        elseif state == STATES.READY then table.insert(logs, "Reactor READY / RESET")
        end
        last_logged_state = state

        local _, log_h = log_window.getSize()
        if #logs > log_h then table.remove(logs, 1) end
    end

    prev = term.redirect(log_window)
    term.clear()
    for i, log_msg in ipairs(logs) do
        term.setCursorPos(1, i)
        local col = log_msg:find("SCRAM") and colors.red or (log_msg:find("STARTED") and colors.green or colors.lightGray)
        colored("> " .. log_msg, col)
    end
    term.redirect(prev)
end

local function handle_input()
    while true do
        local pc = term.native()
        local _, h = pc.getSize()
        local old_term = term.redirect(pc)
        term.setCursorPos(1, h)
        term.setBackgroundColor(colors.black)
        term.clearLine()
        colored("CMD: ", colors.yellow)
        local input = read()
        if input and input:sub(1, 6) == "/burn " then
            local val = tonumber(input:sub(7))
            if val and reactor then pcall(reactor.setBurnRate, val) end
        end
        term.redirect(old_term)
    end
end

local function redstone_restart_loop()
    while true do
        if redstone.getInput("left") then
            break
        end
        os.pullEvent("redstone")
    end
end

local function safe_main_loop()
    while true do
        if REACTOR_NAME ~= "" and peripheral.isPresent(REACTOR_NAME) then
            reactor = peripheral.wrap(REACTOR_NAME)
        else
            reactor = nil
        end

        local hw_ok = false
        if reactor then
            hw_ok = pcall(function()
                local hr = nil
                if reactor.getHeatingRate then hr = reactor.getHeatingRate()
                elseif reactor.getBoilRate then hr = reactor.getBoilRate()
                elseif reactor.getEnvironmentalLoss then hr = reactor.getEnvironmentalLoss()
                end

                data = {
                    lever_on = redstone.getInput("right"),
                    reactor_on = reactor.getStatus(),
                    reactor_burn_rate = reactor.getBurnRate(),
                    max_burn_rate = reactor.getMaxBurnRate and reactor.getMaxBurnRate() or 0,
                    reactor_temp = reactor.getTemperature(),
                    reactor_damage = reactor.getDamagePercent(),
                    reactor_coolant = reactor.getCoolantFilledPercentage(),
                    reactor_waste = reactor.getWasteFilledPercentage(),
                    reactor_fuel = reactor.getFuelFilledPercentage(),
                    heat_capacity = reactor.getHeatCapacity and reactor.getHeatCapacity() or nil,
                    surface_area = reactor.getFuelSurfaceArea and reactor.getFuelSurfaceArea() or nil,
                    boil_efficiency = reactor.getBoilEfficiency and reactor.getBoilEfficiency() or nil,
                    heating_rate = hr,
                }
            end)
        end

        if hw_ok and data then
            temp_diff = data.reactor_temp - last_temp
            last_temp = data.reactor_temp
            startup_timer = data.lever_on and (startup_timer + 1) or 0

            local current_fails = {}
            for _, rule in ipairs(rules) do
                local _, met = pcall(rule.fn)
                if not met then table.insert(current_fails, rule.short) end
            end

            heartbeat_timer = heartbeat_timer + 0.1
            if data.reactor_on ~= last_sent_status or heartbeat_timer >= 2.0 then
                broadcast_status(data.reactor_on)
                last_sent_status = data.reactor_on
                heartbeat_timer = 0
            end

            if #current_fails > 0 and not frozen then
                state = STATES.ESTOP
                estop_reasons = current_fails
                frozen = true
            end

            local is_meltdown = (data.reactor_damage > 0.50) or (data.reactor_temp > 1500)
            local is_fault = (state == STATES.ESTOP) and not is_meltdown
            update_relays(is_meltdown, is_fault)
            adjust_burn_rate_from_relays(reactor)

            if state == STATES.ESTOP then
                pcall(reactor.scram)
                if not data.lever_on and #current_fails == 0 then
                    state = STATES.READY
                    frozen = false
                end
            else
                state = data.lever_on and STATES.RUNNING or STATES.READY
                if state == STATES.RUNNING then pcall(reactor.activate) else pcall(reactor.scram) end
            end
        else
            state = STATES.UNKNOWN
            data = nil
            broadcast_status(false)
        end

        update_info(hw_ok)
        update_rules(hw_ok)
        update_extensions()
        sleep(0.1)
    end
end

while true do
    if MONITOR_NAME ~= "" and peripheral.isPresent(MONITOR_NAME) then
        mon = peripheral.wrap(MONITOR_NAME)
    else
        mon = nil
    end

    if not mon then
        local pc = term.native()
        term.redirect(pc)
        print("ERROR: Monitor '" .. MONITOR_NAME .. "' not found! Retrying...")
        sleep(3)
    else
        mon.setTextScale(1)
        term.redirect(mon)
        term.clear()

        local w, h = term.getSize()
        local header_text = FACILITY_NAME .. " CONTROL ROOM UNIT " .. UNIT_NUMBER
        term.setCursorPos(math.floor((w - #header_text) / 2) + 1, 1)
        colored(header_text, colors.green)

        local margin = 1
        local total_w = w - (margin * 2)
        local left_width = math.floor(total_w * 0.55)
        local right_width = total_w - left_width + 1
        local top_height = math.max(8, math.floor((h - 1) * 0.40))
        local bot_height = h - top_height - 1

        info_window  = make_section("INFORMATION", margin + 1, 2, left_width, top_height)
        rules_window = make_section("SAFETY RULES", margin + 1, 2 + top_height, left_width, bot_height)
        diag_window  = make_section("HEAT STATISTICS", margin + left_width + 1, 2, right_width - 1, top_height)
        log_window   = make_section("ALARM LOG", margin + left_width + 1, 2 + top_height, right_width - 1, bot_height)

        parallel.waitForAny(
            safe_main_loop,
            handle_input,
            redstone_restart_loop,
            bma_listener_loop,
            function() os.pullEventRaw("terminate") end
        )

        local pc = term.native()
        term.redirect(pc)
        term.clear()
        term.setCursorPos(1, 1)
        colored("RTU RESTARTING VIA REDSTONE...", colors.yellow)
        sleep(0.5)
    end
end