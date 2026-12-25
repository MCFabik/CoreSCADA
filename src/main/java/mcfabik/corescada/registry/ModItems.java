package mcfabik.corescada.registry;

import mcfabik.corescada.CoreScada;
import mcfabik.corescada.item.ScadaDriveItem;
import net.minecraft.world.item.Item;
import net.neoforged.bus.api.IEventBus;
import net.neoforged.neoforge.registries.DeferredItem;
import net.neoforged.neoforge.registries.DeferredRegister;

public class ModItems {
    public static final DeferredRegister.Items ITEMS = DeferredRegister.createItems(CoreScada.MOD_ID);

    public static final DeferredItem<ScadaDriveItem> RTU_DRIVE = ITEMS.register("rtu_drive",
            () -> new ScadaDriveItem("rtu", "RTU Telemetry & Control", new Item.Properties().stacksTo(1)));

    public static final DeferredItem<ScadaDriveItem> SAFETY_DRIVE = ITEMS.register("safety_drive",
            () -> new ScadaDriveItem("safety", "Safety & Interlock System", new Item.Properties().stacksTo(1)));

    public static final DeferredItem<ScadaDriveItem> CONDENSER_DRIVE = ITEMS.register("condenser_drive",
            () -> new ScadaDriveItem("condenser", "Condenser & Cooling Loop", new Item.Properties().stacksTo(1)));

    public static final DeferredItem<ScadaDriveItem> TURBINE_DRIVE = ITEMS.register("turbine_drive",
            () -> new ScadaDriveItem("turbine", "Turbine Generator Control", new Item.Properties().stacksTo(1)));

    public static void register(IEventBus eventBus) {
        ITEMS.register(eventBus);
    }
}