package mcfabik.corescada.registry;

import mcfabik.corescada.CoreScada;
import net.minecraft.core.registries.Registries;
import net.minecraft.network.chat.Component;
import net.minecraft.world.item.CreativeModeTab;
import net.minecraft.world.item.ItemStack;
import net.neoforged.bus.api.IEventBus;
import net.neoforged.neoforge.registries.DeferredHolder;
import net.neoforged.neoforge.registries.DeferredRegister;

public class ModCreativeTabs {
    public static final DeferredRegister<CreativeModeTab> CREATIVE_TABS =
            DeferredRegister.create(Registries.CREATIVE_MODE_TAB, CoreScada.MOD_ID);

    public static final DeferredHolder<CreativeModeTab, CreativeModeTab> CORESCADA_TAB =
            CREATIVE_TABS.register("corescada_tab", () -> CreativeModeTab.builder()
                    .title(Component.translatable("itemGroup.corescada"))
                    .icon(() -> new ItemStack(ModBlocks.SLANTED_CONSOLE_SLAB.get()))
                    .displayItems((parameters, output) -> {
                        output.accept(ModBlocks.SLANTED_CONSOLE_SLAB.get());
                        output.accept(ModBlocks.CONSOLE_DESK.get());
                        output.accept(ModBlocks.SERVER_RACK.get());
                        output.accept(ModBlocks.WALL_PANEL.get());
                        output.accept(ModBlocks.SERVER_RACK_VENT.get());

                        output.accept(ModItems.RTU_DRIVE.get());
                        output.accept(ModItems.SAFETY_DRIVE.get());
                        output.accept(ModItems.CONDENSER_DRIVE.get());
                        output.accept(ModItems.TURBINE_DRIVE.get());
                    })
                    .build());

    public static void register(IEventBus eventBus) {
        CREATIVE_TABS.register(eventBus);
    }
}