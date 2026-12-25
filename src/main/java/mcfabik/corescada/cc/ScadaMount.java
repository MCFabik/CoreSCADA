package mcfabik.corescada.cc;

import dan200.computercraft.api.filesystem.FileAttributes;
import dan200.computercraft.api.filesystem.FileOperationException;
import dan200.computercraft.api.filesystem.Mount;
import dan200.computercraft.api.filesystem.MountConstants;
import mcfabik.corescada.CoreScada;
import mcfabik.corescada.item.ScadaDriveItem;
import net.minecraft.world.item.ItemStack;

import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.channels.SeekableByteChannel;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

public class ScadaMount implements Mount {
    private static final String BOOT_FILE = "startup.lua";

    private final ScadaDriveItem driveItem;
    private final Map<String, byte[]> files = new LinkedHashMap<>();

    public ScadaMount(ItemStack stack, ScadaDriveItem driveItem) {
        Objects.requireNonNull(stack, "stack");
        this.driveItem = Objects.requireNonNull(driveItem, "driveItem");

        loadScriptFromResources();
        loadInstallerBootLoader();
    }

    private void loadScriptFromResources() {
        String role = driveItem.getRole();
        String resourcePath = "/assets/" + CoreScada.MOD_ID + "/lua/" + role + ".lua";
        String targetName = role + ".lua";

        try (InputStream in = CoreScada.class.getResourceAsStream(resourcePath)) {
            if (in != null) {
                files.put(targetName, in.readAllBytes());
            } else {
                CoreScada.LOGGER.warn("Missing bundled Lua script {}", resourcePath);
                String missing = "printError(\"Missing bundled script: " + resourcePath + "\")\n";
                files.put(targetName, missing.getBytes(StandardCharsets.UTF_8));
            }
        } catch (IOException e) {
            CoreScada.LOGGER.error("Failed to read SCADA Lua script {}", resourcePath, e);
        }
    }

    private void loadInstallerBootLoader() {
        String role = driveItem.getRole();
        String loader = """
                local role = "%s"
                local scriptName = role .. ".lua"
                local installDir = "corescada"
                local localScript = fs.combine(installDir, scriptName)
                local localCfg = fs.combine(installDir, "config.lua")
                local localRunner = fs.combine(installDir, "run.lua")

                local function trim(s)
                    return tostring(s or ""):match("^%%s*(.-)%%s*$")
                end

                local function normalizePeripheralName(raw, prefix)
                    local v = trim(raw)
                    if v == "" then return "" end
                    if v:match("^%%d+$") then return prefix .. "_" .. v end
                    return v
                end

                local function resolveDiskRoot()
                    if disk and disk.getMountPath then
                        for _, side in ipairs(peripheral.getNames()) do
                            if peripheral.getType(side) == "drive" and disk.isPresent(side) then
                                local mp = disk.getMountPath(side)
                                if mp and fs.exists(fs.combine(mp, scriptName)) then
                                    return mp
                                end
                            end
                        end
                    end
                    local running = shell.getRunningProgram() or ""
                    local dir = fs.getDir(running)
                    if dir and dir ~= "" and dir ~= "." then
                        return dir:match("^([^/]+)") or dir
                    end
                    return "disk"
                end

                local function loadLuaTable(path)
                    if not fs.exists(path) then return nil end
                    local f = fs.open(path, "r")
                    if not f then return nil end
                    local raw = f.readAll()
                    f.close()
                    if not raw or raw:match("^%%s*$") then return nil end
                    local fn = load("return " .. raw)
                    if not fn then return nil end
                    local ok, data = pcall(fn)
                    if ok and type(data) == "table" then return data end
                    return nil
                end

                local function saveConfig(path, cfg)
                    local valveLines = { "  valves = {" }
                    if type(cfg.valves) == "table" then
                        for _, v in ipairs(cfg.valves) do
                            table.insert(valveLines, string.format('    %%q,', v))
                        end
                    end
                    table.insert(valveLines, "  },")

                    local lines = {
                        "{",
                        string.format('  role = %%q,', role),
                        string.format('  facility = %%q,', cfg.facility or "NUCLEAR POWER PLANT"),
                        string.format('  unit = %%q,', cfg.unit or "1"),
                        string.format('  reactor = %%q,', cfg.reactor or ""),
                        string.format('  monitor = %%q,', cfg.monitor or ""),
                        string.format('  channel = %%d,', tonumber(cfg.channel) or 100),
                        string.format('  relay_meltdown = %%q,', cfg.relay_meltdown or ""),
                        string.format('  relay_fault = %%q,', cfg.relay_fault or ""),
                        table.concat(valveLines, "\\n"),
                        "}"
                    }
                    fs.makeDir(fs.getDir(path))
                    local f = fs.open(path, "w")
                    if not f then
                        error("Cannot write local config: " .. path)
                    end
                    f.write(table.concat(lines, "\\n"))
                    f.close()
                end

                local function promptConfig()
                    term.clear()
                    term.setCursorPos(1, 1)
                    print("=== CoreSCADA Local Installer ===")
                    print("Role: " .. string.upper(role))
                    print("Target: " .. installDir .. "/")
                    print("Tip: Enter index (0) or full name.")
                    print("")

                    write("Facility name [NUCLEAR POWER PLANT]: ")
                    local facility = trim(read())
                    if facility == "" then facility = "NUCLEAR POWER PLANT" end

                    write("Unit / TG [1]: ")
                    local unit = trim(read())
                    if unit == "" then unit = "1" end

                    write("Reactor id/name (e.g. 0 or fissionReactorLogicAdapter_0): ")
                    local reactor = normalizePeripheralName(read(), "fissionReactorLogicAdapter")

                    write("Monitor id/name (e.g. 0 or monitor_0): ")
                    local monitor = normalizePeripheralName(read(), "monitor")

                    write("Modem channel [100]: ")
                    local chRaw = trim(read())
                    local channel = tonumber(chRaw) or 100

                    local relay_meltdown = ""
                    local relay_fault = ""
                    local valves = {}

                    if role == "rtu" then
                        write("Meltdown relay id/name (e.g. 0 or redstone_relay_0): ")
                        relay_meltdown = normalizePeripheralName(read(), "redstone_relay")
                        write("Fault relay id/name (e.g. 1 or redstone_relay_1): ")
                        relay_fault = normalizePeripheralName(read(), "redstone_relay")
                    elseif role == "turbine" or role == "condenser" then
                        write("Turbine valves (e.g. 0,1 or turbineValve_0,turbineValve_1): ")
                        local rawValves = read() or ""
                        for v in string.gmatch(rawValves, "([^,]+)") do
                            local norm = normalizePeripheralName(v, "turbineValve")
                            if norm ~= "" then table.insert(valves, norm) end
                        end
                    end

                    local cfg = {
                        facility = facility,
                        unit = unit,
                        reactor = reactor,
                        monitor = monitor,
                        channel = channel,
                        relay_meltdown = relay_meltdown,
                        relay_fault = relay_fault,
                        valves = valves,
                    }
                    saveConfig(localCfg, cfg)
                    return cfg
                end

                local diskRoot = resolveDiskRoot()
                local diskScript = fs.combine(diskRoot, scriptName)

                fs.makeDir(installDir)
                if fs.exists(diskScript) then
                    if fs.exists(localScript) then fs.delete(localScript) end
                    fs.copy(diskScript, localScript)
                end

                local cfg = loadLuaTable(localCfg)
                if not cfg then
                    cfg = promptConfig()
                end

                local runnerCode = table.concat({
                    'local cfgPath = "' .. localCfg .. '"',
                    'local scriptPath = "' .. localScript .. '"',
                    'local f = fs.open(cfgPath, "r")',
                    'if not f then printError("Missing " .. cfgPath) return end',
                    'local raw = f.readAll(); f.close()',
                    'local fn = load("return " .. (raw or ""))',
                    'local ok, cfg = pcall(fn)',
                    'if not ok or type(cfg) ~= "table" then printError("Invalid config.lua") return end',
                    'local app, err = loadfile(scriptPath)',
                    'if app then app(cfg) else printError(err) end',
                }, "\\n")

                local rf = fs.open(localRunner, "w")
                if rf then
                    rf.write(runnerCode)
                    rf.close()
                end

                local pcStartup = 'if fs.exists("' .. localRunner .. '") then shell.run("' .. localRunner .. '") end\\n'
                local sf = fs.open("startup.lua", "w")
                if sf then
                    sf.write(pcStartup)
                    sf.close()
                end

                print("Installed to " .. installDir .. "/. You can eject the disk.")
                shell.run(localRunner)
                """.formatted(role);
        files.put(BOOT_FILE, loader.getBytes(StandardCharsets.UTF_8));
    }

    private String normalize(String path) {
        String p = path.replace('\\', '/');
        while (p.startsWith("/")) p = p.substring(1);
        while (p.endsWith("/")) p = p.substring(0, p.length() - 1);
        return p;
    }

    @Override
    public boolean exists(String path) {
        String p = normalize(path);
        return p.isEmpty() || files.containsKey(p);
    }

    @Override
    public boolean isDirectory(String path) {
        return normalize(path).isEmpty();
    }

    @Override
    public void list(String path, List<String> contents) {
        if (normalize(path).isEmpty()) {
            contents.addAll(files.keySet());
        }
    }

    @Override
    public long getSize(String path) {
        byte[] data = files.get(normalize(path));
        return data != null ? data.length : 0L;
    }

    @Override
    public FileAttributes getAttributes(String path) throws FileOperationException {
        String p = normalize(path);
        if (p.isEmpty()) {
            return new FileAttributes(true, 0L);
        }
        byte[] data = files.get(p);
        if (data == null) {
            throw new FileOperationException(path, MountConstants.NO_SUCH_FILE);
        }
        return new FileAttributes(false, data.length);
    }

    @Override
    public SeekableByteChannel openForRead(String path) throws IOException {
        byte[] data = files.get(normalize(path));
        if (data == null) {
            throw new IOException(MountConstants.NO_SUCH_FILE + ": " + path);
        }
        return new ReadOnlyByteChannel(data);
    }

    private static final class ReadOnlyByteChannel implements SeekableByteChannel {
        private final byte[] data;
        private int position = 0;
        private boolean open = true;

        private ReadOnlyByteChannel(byte[] data) {
            this.data = data;
        }

        @Override
        public int read(ByteBuffer dst) throws IOException {
            if (!open) throw new IOException("Closed");
            if (position >= data.length) return -1;
            int n = Math.min(dst.remaining(), data.length - position);
            dst.put(data, position, n);
            position += n;
            return n;
        }

        @Override
        public int write(ByteBuffer src) throws IOException {
            throw new IOException(MountConstants.ACCESS_DENIED);
        }

        @Override
        public long position() {
            return position;
        }

        @Override
        public SeekableByteChannel position(long newPosition) throws IOException {
            if (newPosition < 0) throw new IOException("Negative position");
            this.position = (int) Math.min(newPosition, data.length);
            return this;
        }

        @Override
        public long size() {
            return data.length;
        }

        @Override
        public SeekableByteChannel truncate(long size) throws IOException {
            throw new IOException(MountConstants.ACCESS_DENIED);
        }

        @Override
        public boolean isOpen() {
            return open;
        }

        @Override
        public void close() {
            open = false;
        }
    }
}