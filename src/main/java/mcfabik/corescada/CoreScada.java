package mcfabik.corescada;

import com.mojang.logging.LogUtils;
import mcfabik.corescada.cc.ScadaDriveMedia;
import mcfabik.corescada.network.ModNetworking;
import mcfabik.corescada.registry.ModBlockEntities;
import mcfabik.corescada.registry.ModBlocks;
import mcfabik.corescada.registry.ModCreativeTabs;
import mcfabik.corescada.registry.ModDataComponents;
import mcfabik.corescada.registry.ModItems;
import net.neoforged.bus.api.IEventBus;
import net.neoforged.fml.ModContainer;
import net.neoforged.fml.common.Mod;
import net.neoforged.fml.event.lifecycle.FMLCommonSetupEvent;
import org.slf4j.Logger;

@Mod(CoreScada.MOD_ID)
public class CoreScada {
    public static final String MOD_ID = "corescada";
    public static final Logger LOGGER = LogUtils.getLogger();

    public CoreScada(IEventBus modEventBus, ModContainer modContainer) {
        ModDataComponents.DATA_COMPONENT_TYPES.register(modEventBus);
        ModBlocks.BLOCKS.register(modEventBus);
        ModItems.ITEMS.register(modEventBus);
        ModBlockEntities.BLOCK_ENTITIES.register(modEventBus);
        ModCreativeTabs.CREATIVE_TABS.register(modEventBus);

        modEventBus.addListener(ModNetworking::registerPayloads);
        modEventBus.addListener(this::onCommonSetup);
    }

    private void onCommonSetup(FMLCommonSetupEvent event) {
        event.enqueueWork(ScadaDriveMedia::registerMediaProvider);
    }
}