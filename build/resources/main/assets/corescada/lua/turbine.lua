----------- MEKANISM TURBINE DASHBOARD (WIRED MODEM RECEIVER) -----------
local version = "6.5.3-manual"

local args = { ... }
local cfg = type(args[1]) == "table" and args[1] or {}

local function trim(s)
    return tostring(s or ""):match("^%s*(.-)%s*$")
end

-- === CONFIGURATION (manual peripheral names only) ===
local FACILITY_NAME = trim(cfg.facility) ~= "" and trim(cfg.facility) or "NPP"
local TG_NUMBER     = trim(cfg.tg or cfg.unit) ~= "" and trim(cfg.tg or cfg.unit) or "2"
local REACTOR_NAME  = trim(cfg.reactor)
local MONITOR_NAME  = trim(cfg.monitor)
local MODEM_CHANNEL = tonumber(cfg.channel) or 100

local TURBINE_VALVES = type(cfg.valves) == "table" and #cfg.valves > 0 and cfg.valves or {
    "turbineValve_X",
    "turbineValve_Y",
}
-- ====================================================

local allValves = {}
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

local function format_fe(amount)
    if amount >= 10^6 then return string.format("%.2f MFE", amount / 10^6)
    elseif amount >= 10^3 then return string.format("%.1f kFE", amount / 10^3)
    else return string.format("%.0f FE", amount) end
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
    local foundValves = {}
    local mFound = nil

    if MONITOR_NAME ~= "" and peripheral.isPresent(MONITOR_NAME) then
        mFound = peripheral.wrap(MONITOR_NAME)
    end

    if REACTOR_NAME ~= "" and peripheral.isPresent(REACTOR_NAME) then
        reactor = peripheral.wrap(REACTOR_NAME)
    else
        reactor = nil
    end

    for _, rawName in ipairs(TURBINE_VALVES) do
        local name = trim(rawName)
        if name ~= "" and peripheral.isPresent(name) then
            table.insert(foundValves, peripheral.wrap(name))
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

    allValves = foundValves
    return mFound
end

local function safeVal(ok, val)
    if not ok or not val then return 0 end
    if type(val) == "table" then return val.amount or 0 end
    return tonumber(val) or 0
end

local function getSystemTotals()
    local data = { energy = 0, maxEnergy = 0, steam = 0, maxSteam = 0, prod = 0, flow = 0, water = 0, dump = "IDLE" }

    for _, v in ipairs(allValves) do
        data.energy = data.energy + (safeVal(pcall(v.getEnergy)) * 0.4)
        data.maxEnergy = data.maxEnergy + (safeVal(pcall(v.getMaxEnergy)) * 0.4)
        data.steam = data.steam + safeVal(pcall(v.getSteam))
        data.maxSteam = data.maxSteam + safeVal(pcall(v.getSteamCapacity))
        data.prod = data.prod + (safeVal(pcall(v.getProductionRate)) * 0.4)

        local okF, fVal = pcall(v.getLastFlowRate)
        if not okF or fVal == 0 then okF, fVal = pcall(v.getFlowRate) end
        local currentFlow = safeVal(okF, fVal)
        data.flow = data.flow + currentFlow

        local okD, dv = pcall(v.getDumpingMode)
        local currentDump = okD and tostring(dv) or "IDLE"
        if currentDump ~= "IDLE" then data.dump = currentDump end

        if currentDump == "IDLE" then
            data.water = data.water + currentFlow
        end
    end
    return data
end

local function update_dashboard(disabled)
    if not monitor or not info_window or not data_window then return end
    local system = getSystemTotals()
    local winW = data_window.getSize()
    local col2 = math.floor(winW / 2) + 2

    local reactorConnected = (reactor ~= nil)
    local isReactorEnabled = false
    if reactor then
        local okS, sVal = pcall(reactor.getStatus)
        isReactorEnabled = okS and sVal or false
    end

    local turbinesConnected = (#allValves > 0)
    local isTurbineActive = turbinesConnected and (system.flow > 0 or system.prod > 0)

    local header = FACILITY_NAME .. " - TG-" .. TG_NUMBER
    monitor.setCursorPos(math.floor((monitor.getSize() - #header) / 2) + 1, 1)
    m_colored(monitor, header, disabled and colors.gray or colors.green, colors.black)

    info_window.clear()
    info_window.setCursorPos(1, 1)
    m_colored(info_window, "SYSTEM:   ", colors.white)
    m_colored(info_window, "MEKANISM TURBINES", colors.cyan)

    info_window.setCursorPos(1, 3)
    m_colored(info_window, "STATUS:   ", colors.white)

    if not turbinesConnected then
        m_colored(info_window, "NO TURBINE DETECTED", colors.red)
    elseif not reactorConnected then
        m_colored(info_window, "NO REACTOR DETECTED", colors.red)
    elseif not isReactorEnabled and not isTurbineActive then
        m_colored(info_window, "RX DIS / TURB OFF", colors.red)
    elseif not isReactorEnabled then
        m_colored(info_window, "REACTOR DISABLED", colors.orange)
    elseif not isTurbineActive then
        m_colored(info_window, "TURBINE OFFLINE", colors.orange)
    else
        m_colored(info_window, "ONLINE", colors.lime)
    end

    data_window.clear()
    data_window.setCursorPos(1, 1)
    m_colored(data_window, "TOTAL ENERGY:", colors.yellow)
    data_window.setCursorPos(1, 2)
    local ePerc = (system.energy / math.max(1, system.maxEnergy)) * 100
    m_colored(data_window, string.format(" > %.1f%%", ePerc), (disabled or not turbinesConnected) and colors.gray or colors.blue)

    data_window.setCursorPos(1, 4)
    m_colored(data_window, "STEAM INV:", colors.white)
    data_window.setCursorPos(1, 5)
    local sPerc = (system.steam / math.max(1, system.maxSteam)) * 100
    m_colored(data_window, string.format(" > %.2f%%", sPerc), (disabled or not turbinesConnected) and colors.gray or colors.white)

    data_window.setCursorPos(1, 7)
    m_colored(data_window, "DUMPING MODE:", colors.white)
    data_window.setCursorPos(1, 8)
    m_colored(data_window, " > " .. system.dump, (disabled or not turbinesConnected) and colors.gray or (system.dump == "IDLE" and colors.white or colors.orange))

    data_window.setCursorPos(col2, 1)
    m_colored(data_window, "TOTAL GEN:", colors.yellow)
    data_window.setCursorPos(col2, 2)
    m_colored(data_window, format_fe(system.prod) .. "/t", (disabled or not turbinesConnected) and colors.gray or colors.lime)

    data_window.setCursorPos(col2, 4)
    m_colored(data_window, "STEAM FLOW:", colors.white)
    data_window.setCursorPos(col2, 5)
    m_colored(data_window, string.format("%.1f mB/t", system.flow), (disabled or not turbinesConnected) and colors.gray or colors.cyan)

    data_window.setCursorPos(col2, 7)
    m_colored(data_window, "WATER OUT:", colors.white)
    data_window.setCursorPos(col2, 8)
    m_colored(data_window, string.format("%.1f mB/t", system.water), (disabled or not turbinesConnected) and colors.gray or colors.blue)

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