----------- MEKANISM SAFETY & RAD DASHBOARD (REAL REACTOR THERMAL DECAY) -----------
local version = "6.5.0-manual"

local args = { ... }
local cfg = type(args[1]) == "table" and args[1] or {}

local function trim(s)
    return tostring(s or ""):match("^%s*(.-)%s*$")
end

-- === CONFIGURATION (manual peripheral names only) ===
local FACILITY_NAME = trim(cfg.facility) ~= "" and trim(cfg.facility) or "NUCLEAR POWER PLANT"
local REACTOR_NAME  = trim(cfg.reactor)
local MONITOR_NAME  = trim(cfg.monitor)
local MODEM_CHANNEL = tonumber(cfg.channel) or 100
-- ====================================================

local monitor = nil
local reactor = nil
local modem = nil
local info_window, data_window
local is_disabled = false

local function m_colored(win, text, fg, bg)
    win.setTextColor(fg or colors.white)
    win.setBackgroundColor(bg or colors.black)
    win.write(text)
end

local function draw_rtu_frame(name, x, y, w, h)
    if not monitor then return end
    for row = 1, h do
        monitor.setCursorPos(x, y + row - 1)
        local char = (row == 1 or row == h) and "\127" or " "
        monitor.setTextColor(colors.gray)
        monitor.setBackgroundColor(colors.black)
        monitor.write("\127" .. string.rep(char, w - 2) .. "\127")
    end
    monitor.setCursorPos(x + 2, y)
    m_colored(monitor, " " .. name .. " ", colors.white, colors.black)
end

local function initPeripherals()
    local mFound = nil
    if MONITOR_NAME ~= "" and peripheral.isPresent(MONITOR_NAME) then
        mFound = peripheral.wrap(MONITOR_NAME)
    end

    if REACTOR_NAME ~= "" and peripheral.isPresent(REACTOR_NAME) then
        reactor = peripheral.wrap(REACTOR_NAME)
    else
        reactor = nil
    end

    for _, name in ipairs(peripheral.getNames()) do
        if peripheral.getType(name) == "modem" then
            modem = peripheral.wrap(name)
            if not modem.isOpen(MODEM_CHANNEL) then
                modem.open(MODEM_CHANNEL)
            end
            break
        end
    end

    return mFound
end

local function safeVal(ok, val)
    if not ok or not val then return 0 end
    if type(val) == "table" then return val.amount or 0 end
    return tonumber(val) or 0
end

local function update_dashboard(disabled)
    if not monitor or not info_window or not data_window then return end
    local winW = data_window.getSize()
    local col2 = math.floor(winW / 2) + 2

    local reactorConnected = (reactor ~= nil)
    local damagePercent, tempK, isStatusOnline = 0, 273.15, false
    if reactor then
        local okD, dVal = pcall(reactor.getDamagePercent)
        local okT, tVal = pcall(reactor.getTemperature)
        local okS, sVal = pcall(reactor.getStatus)

        damagePercent = safeVal(okD, dVal)
        tempK = safeVal(okT, tVal)
        isStatusOnline = okS and sVal or false
    end

    local baseRad = 0.12
    local tempFactor = math.max(0, (tempK - 300) / 1000)
    local realRadU7 = baseRad + (damagePercent * 15.5) + (tempFactor * 0.5)
    local realRadAux = (baseRad * 1.1) + (damagePercent * 8.2) + (tempFactor * 0.2)
    local realPressure = 101.2 + (math.max(0, tempK - 373.15) / 500)
    local realVentFlow = (not reactorConnected or disabled) and 0.0 or (isStatusOnline and 98.4 or (tempK > 350 and 45.0 or 0.0))

    local header = FACILITY_NAME .. " - EMERGENCY PROTECTION"
    monitor.setCursorPos(math.floor((monitor.getSize() - #header) / 2) + 1, 1)
    m_colored(monitor, header, (not reactorConnected or (disabled and realVentFlow == 0)) and colors.gray or colors.orange, colors.black)

    info_window.clear()
    info_window.setCursorPos(1, 1)
    m_colored(info_window, "SYSTEM:   ", colors.white)
    m_colored(info_window, "SAFETY & RADIATION", colors.orange)

    info_window.setCursorPos(1, 3)
    m_colored(info_window, "ECCS:     ", colors.white)
    if not reactorConnected then
        m_colored(info_window, "NO REACTOR DETECTED", colors.red)
    elseif disabled then
        m_colored(info_window, realVentFlow > 0 and "ECCS DEACTIVATING" or "OFFLINE / DISABLED", realVentFlow > 0 and colors.orange or colors.red)
    else
        m_colored(info_window, damagePercent > 0 and "ECCS TRIPPED" or "READY / STANDBY", damagePercent > 0 and colors.red or colors.lime)
    end

    data_window.clear()
    data_window.setCursorPos(1, 1)
    m_colored(data_window, "TELEMETRY RAD:", colors.yellow)

    data_window.setCursorPos(1, 3)
    m_colored(data_window, " > UNIT CORE:", colors.white)
    data_window.setCursorPos(1, 4)
    if not reactorConnected then
        m_colored(data_window, "   N/A", colors.gray)
    else
        local radColor = realRadU7 > 10 and colors.red or (realRadU7 > 1 and colors.yellow or colors.green)
        m_colored(data_window, string.format("   %.2f uSv/h", realRadU7 + (math.random(-1, 1) / 100)), disabled and colors.gray or radColor)
    end

    data_window.setCursorPos(1, 6)
    m_colored(data_window, " > AUX BLDG V: ", colors.white)
    data_window.setCursorPos(1, 7)
    if not reactorConnected then
        m_colored(data_window, "   N/A", colors.gray)
    else
        local auxColor = realRadAux > 5 and colors.red or (realRadAux > 0.5 and colors.yellow or colors.green)
        m_colored(data_window, string.format("   %.2f uSv/h", realRadAux + (math.random(-1, 1) / 100)), disabled and colors.gray or auxColor)
    end

    data_window.setCursorPos(col2, 1)
    m_colored(data_window, "REACTOR HALL:", colors.yellow)
    data_window.setCursorPos(col2, 2)
    if not reactorConnected then
        m_colored(data_window, "N/A", colors.gray)
    else
        m_colored(data_window, string.format("%.1f kPa", realPressure + (math.random(-1, 1) / 10)), disabled and colors.gray or colors.white)
    end

    data_window.setCursorPos(col2, 4)
    m_colored(data_window, "DIESEL GEN:", colors.white)
    data_window.setCursorPos(col2, 5)
    if not reactorConnected or disabled then
        m_colored(data_window, " > OFF / MANUAL", colors.red)
    else
        m_colored(data_window, " > STBY / 100%", colors.lime)
    end

    data_window.setCursorPos(col2, 7)
    m_colored(data_window, "VENTILATION V:", colors.cyan)
    data_window.setCursorPos(col2, 8)
    if not reactorConnected or realVentFlow == 0 then
        m_colored(data_window, " > FLOW: 0.0%", colors.gray)
    else
        m_colored(data_window, string.format(" > FLOW: %.1f%%", realVentFlow + (math.random(-2, 2) / 10)), disabled and colors.orange or colors.green)
    end

    for i = 1, 8 do
        data_window.setCursorPos(col2 - 2, i)
        m_colored(data_window, "|", colors.gray)
    end
end

monitor = initPeripherals()
if not monitor then
    print("Error: Monitor '" .. MONITOR_NAME .. "' could not be found!")
    return
end

monitor.setTextScale(1)
monitor.clear()
local mW = monitor.getSize()
draw_rtu_frame("INFORMATION", 2, 2, mW - 2, 6)
draw_rtu_frame("SYSTEM PERFORMANCE & STORAGE", 2, 9, mW - 2, 11)
info_window = window.create(monitor, 4, 4, mW - 6, 3)
data_window = window.create(monitor, 4, 11, mW - 6, 8)

local function listen_network()
    while true do
        local _, _, channel, _, message = os.pullEvent("modem_message")
        if channel == MODEM_CHANNEL and type(message) == "table" and message.active ~= nil then
            is_disabled = not message.active
        end
    end
end

local function render_loop()
    while true do
        initPeripherals()
        update_dashboard(is_disabled)
        sleep(0.5)
    end
end

parallel.waitForAny(listen_network, render_loop)