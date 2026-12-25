package mcfabik.corescada.registry;

import mcfabik.corescada.CoreScada;
import mcfabik.corescada.blockentity.SlantedConsoleBlockEntity;
import net.minecraft.core.registries.Registries;
import net.minecraft.world.level.block.entity.BlockEntityType;
import net.neoforged.bus.api.IEventBus;
import net.neoforged.neoforge.registries.DeferredHolder;
import net.neoforged.neoforge.registries.DeferredRegister;

public class ModBlockEntities {
    public static final DeferredRegister<BlockEntityType<?>> BLOCK_ENTITIES =
            DeferredRegister.create(Registries.BLOCK_ENTITY_TYPE, CoreScada.MOD_ID);

    @SuppressWarnings("DataFlowIssue")
    public static final DeferredHolder<BlockEntityType<?>, BlockEntityType<SlantedConsoleBlockEntity>> SLANTED_CONSOLE =
            BLOCK_ENTITIES.register("slanted_console", () -> BlockEntityType.Builder
                    .of(SlantedConsoleBlockEntity::new, ModBlocks.SLANTED_CONSOLE_SLAB.get())
                    .build(null));

    public static void register(IEventBus eventBus) {
        BLOCK_ENTITIES.register(eventBus);
    }
}