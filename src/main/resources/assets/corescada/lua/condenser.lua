----------- COMBINED MEKANISM MCP & CONDENSER DASHBOARD (2 PUMPS) -----------
local version = "6.5.4-manual"

local args = { ... }
local cfg = type(args[1]) == "table" and args[1] or {}

local function trim(s)
    return tostring(s or ""):match("^%s*(.-)%s*$")
end

-- === CONFIGURATION (manual peripheral names only) ===
local FACILITY_NAME = trim(cfg.facility) ~= "" and trim(cfg.facility) or "NPP"
local MONITOR_NAME  = trim(cfg.monitor)
local REACTOR_NAME  = trim(cfg.reactor)
local MODEM_CHANNEL = tonumber(cfg.channel) or 100

local TURBINE_VALVES = type(cfg.valves) == "table" and #cfg.valves > 0 and cfg.valves or {
    "turbineValve_X",
    "turbineValve_Y",
}
-- ====================================================

local monitor = nil
local reactor = nil
local modem = nil
local info_window, data_window
local attachedValves = {}
local is_disabled = false
local currentPumpFlow = 0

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

    attachedValves = {}
    for _, rawName in ipairs(TURBINE_VALVES) do
        local vName = trim(rawName)
        if vName ~= "" and peripheral.isPresent(vName) then
            table.insert(attachedValves, peripheral.wrap(vName))
        end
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

local function getRealTurbineFlow()
    local totalFlow = 0
    for _, v in ipairs(attachedValves) do
        local okF, fVal = pcall(v.getLastFlowRate)
        if not okF or fVal == 0 then okF, fVal = pcall(v.getFlowRate) end
        totalFlow = totalFlow + safeVal(okF, fVal)
    end
    return totalFlow
end

local function getRealWaterReturnFlow()
    local totalWater = 0
    for _, v in ipairs(attachedValves) do
        local okD, dv = pcall(v.getDumpingMode)
        local dumpMode = okD and tostring(dv) or "IDLE"
        if dumpMode == "IDLE" then
            local okF, fVal = pcall(v.getLastFlowRate)
            if not okF or fVal == 0 then okF, fVal = pcall(v.getFlowRate) end
            totalWater = totalWater + safeVal(okF, fVal)
        end
    end
    return totalWater
end

local function update_dashboard(disabled)
    if not monitor or not info_window or not data_window then return end
    local winW = data_window.getSize()
    local col2 = math.floor(winW / 2) + 2

    local reactorConnected = (reactor ~= nil)
    local coolantAmount, coolantCapacity, tempK, isStatusOnline = 0, 1, 273.15, false
    if reactor then
        local okC, cVal = pcall(reactor.getCoolant)
        local okCC, ccVal = pcall(reactor.getCoolantCapacity)
        local okT, tVal = pcall(reactor.getTemperature)
        local okS, sVal = pcall(reactor.getStatus)

        coolantAmount = safeVal(okC, cVal)
        coolantCapacity = math.max(1, safeVal(okCC, ccVal))
        tempK = safeVal(okT, tVal)
        isStatusOnline = okS and sVal or false
    end

    local turbineFlow = getRealTurbineFlow()
    local realWaterFlow = getRealWaterReturnFlow()
    local separatorLevel = (coolantAmount / coolantCapacity) * 100

    local realPressure = 0.00
    if reactorConnected then
        realPressure = math.max(0.00, math.min(10.0, ((tempK - 273.15) / 100) * 0.85))
        if realPressure > 0.05 and not disabled then
            realPressure = realPressure + (math.random(-2, 2) / 100)
        end
    end

    local targetPumpFlow = math.floor(turbineFlow / 2)
    if currentPumpFlow < targetPumpFlow then
        currentPumpFlow = math.min(targetPumpFlow, currentPumpFlow + math.max(100, math.floor((targetPumpFlow - currentPumpFlow) * 0.4)))
    elseif currentPumpFlow > targetPumpFlow then
        currentPumpFlow = math.max(targetPumpFlow, currentPumpFlow - math.max(30, math.floor((currentPumpFlow - targetPumpFlow) * 0.15)))
    end

    local p1Flow = currentPumpFlow == 0 and 0 or (currentPumpFlow + math.random(-15, 15))
    local p2Flow = currentPumpFlow == 0 and 0 or (currentPumpFlow + math.random(-12, 12))

    local feedTemp = realWaterFlow == 0 and 20.0 or math.min(165.4, 20.0 + (realWaterFlow / 40))
    local vac = realWaterFlow == 0 and 101.32 or 96.20
    local condLevel = realWaterFlow == 0 and 15.0 or 84.3

    local header = FACILITY_NAME .. " - MCP & CONDENSER"
    monitor.setCursorPos(math.floor((monitor.getSize() - #header) / 2) + 1, 1)
    m_colored(monitor, header, (not reactorConnected or (disabled and currentPumpFlow == 0)) and colors.gray or colors.yellow, colors.black)

    info_window.clear()
    info_window.setCursorPos(1, 1)
    m_colored(info_window, "SYSTEM:   ", colors.white)
    m_colored(info_window, "MCP & CONDENSER CIRCUIT", colors.cyan)

    info_window.setCursorPos(1, 3)
    m_colored(info_window, "STATUS:   ", colors.white)
    if not reactorConnected then
        m_colored(info_window, "NO REACTOR DETECTED", colors.red)
    elseif disabled then
        m_colored(info_window, (currentPumpFlow > 0 or realWaterFlow > 0) and "SHUTDOWN / COASTING" or "OFFLINE / SHUTDOWN", (currentPumpFlow > 0 or realWaterFlow > 0) and colors.orange or colors.red)
    else
        m_colored(info_window, isStatusOnline and "NOMINAL" or "STANDBY", isStatusOnline and colors.lime or colors.orange)
    end

    data_window.clear()
    data_window.setCursorPos(1, 1)
    m_colored(data_window, "MCP TELEMETRY:", colors.yellow)

    if currentPumpFlow == 0 then
        data_window.setCursorPos(1, 2)
        m_colored(data_window, " > 3: OFF", colors.gray)
        data_window.setCursorPos(1, 3)
        m_colored(data_window, " > 4: OFF", colors.gray)
    else
        local pumpColor = disabled and colors.orange or colors.green
        data_window.setCursorPos(1, 2)
        m_colored(data_window, string.format(" > 3: %d mB/t", p1Flow), pumpColor)
        data_window.setCursorPos(1, 3)
        m_colored(data_window, string.format(" > 4: %d mB/t", p2Flow), pumpColor)
    end

    data_window.setCursorPos(1, 5)
    m_colored(data_window, "DRUM SEPARATOR:", colors.yellow)
    data_window.setCursorPos(1, 6)
    if not reactorConnected then
        m_colored(data_window, " > N/A", colors.gray)
    else
        m_colored(data_window, string.format(" > %.1f%% LVL", separatorLevel), separatorLevel < 20 and colors.red or colors.blue)
    end

    data_window.setCursorPos(1, 8)
    m_colored(data_window, "CORE PRESSURE:", colors.white)
    data_window.setCursorPos(1, 9)
    if not reactorConnected or realPressure <= 0.01 then
        m_colored(data_window, " > 0.00 MPa", colors.gray)
    else
        m_colored(data_window, string.format(" > %.2f MPa", realPressure), disabled and colors.orange or colors.cyan)
    end

    data_window.setCursorPos(col2, 1)
    m_colored(data_window, "CONDENSER TELEMETRY:", colors.yellow)

    data_window.setCursorPos(col2, 2)
    m_colored(data_window, string.format("HOTWELL: %.1f%%", condLevel + (realWaterFlow > 0 and (math.random(-3, 3) / 10) or 0)), colors.blue)

    data_window.setCursorPos(col2, 3)
    m_colored(data_window, string.format("VACUUM:  %.2f kPa", vac + (realWaterFlow > 0 and (math.random(-2, 2) / 10) or 0)), disabled and colors.orange or colors.white)

    data_window.setCursorPos(col2, 5)
    m_colored(data_window, "WATER RETURN:", colors.yellow)
    data_window.setCursorPos(col2, 6)
    if realWaterFlow == 0 then
        m_colored(data_window, " > 0 mB/t", colors.gray)
    else
        m_colored(data_window, string.format(" > %d mB/t", realWaterFlow), disabled and colors.orange or colors.lime)
    end

    data_window.setCursorPos(col2, 8)
    m_colored(data_window, "FEEDWATER TEMP:", colors.white)
    data_window.setCursorPos(col2, 9)
    m_colored(data_window, string.format(" > %.1f C", feedTemp + (realWaterFlow > 0 and (math.random(-3, 3) / 10) or 0)), colors.orange)

    for i = 1, 9 do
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
data_window = window.create(monitor, 4, 11, mW - 6, 9)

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