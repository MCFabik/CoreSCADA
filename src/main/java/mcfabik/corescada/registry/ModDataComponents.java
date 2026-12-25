package mcfabik.corescada.registry;

import com.mojang.serialization.Codec;
import mcfabik.corescada.CoreScada;
import net.minecraft.core.component.DataComponentType;
import net.minecraft.core.registries.Registries;
import net.minecraft.network.codec.ByteBufCodecs;
import net.neoforged.neoforge.registries.DeferredHolder;
import net.neoforged.neoforge.registries.DeferredRegister;

public class ModDataComponents {
    public static final DeferredRegister<DataComponentType<?>> DATA_COMPONENT_TYPES =
            DeferredRegister.createDataComponents(Registries.DATA_COMPONENT_TYPE, CoreScada.MOD_ID);

    public static final DeferredHolder<DataComponentType<?>, DataComponentType<String>> DRIVE_LABEL =
            DATA_COMPONENT_TYPES.register("drive_label", () -> DataComponentType.<String>builder()
                    .persistent(Codec.STRING)
                    .networkSynchronized(ByteBufCodecs.STRING_UTF8)
                    .build());

    public static final DeferredHolder<DataComponentType<?>, DataComponentType<String>> DRIVE_CONFIG =
            DATA_COMPONENT_TYPES.register("drive_config", () -> DataComponentType.<String>builder()
                    .persistent(Codec.STRING)
                    .networkSynchronized(ByteBufCodecs.STRING_UTF8)
                    .build());
}