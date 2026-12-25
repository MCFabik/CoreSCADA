package mcfabik.corescada.cc;

import dan200.computercraft.api.ComputerCraftAPI;
import dan200.computercraft.api.filesystem.Mount;
import dan200.computercraft.api.media.IMedia;
import dan200.computercraft.api.media.MediaProvider;
import mcfabik.corescada.item.ScadaDriveItem;
import mcfabik.corescada.registry.ModDataComponents;
import net.minecraft.core.HolderLookup;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.item.ItemStack;
import org.jetbrains.annotations.Nullable;

public class ScadaDriveMedia implements IMedia {
    private final ItemStack stack;
    private final ScadaDriveItem driveItem;

    public ScadaDriveMedia(ItemStack stack, ScadaDriveItem driveItem) {
        this.stack = stack;
        this.driveItem = driveItem;
    }

    @Override
    public @Nullable String getLabel(HolderLookup.Provider registries, ItemStack stack) {
        String custom = stack.get(ModDataComponents.DRIVE_LABEL.get());
        if (custom != null && !custom.isBlank()) {
            return custom;
        }
        return "CoreSCADA " + driveItem.getRole().toUpperCase();
    }

    @Override
    public boolean setLabel(ItemStack stack, @Nullable String label) {
        if (label == null || label.isBlank()) {
            stack.remove(ModDataComponents.DRIVE_LABEL.get());
        } else {
            stack.set(ModDataComponents.DRIVE_LABEL.get(), label);
        }
        return true;
    }

    @Override
    public @Nullable Mount createDataMount(ItemStack stack, ServerLevel level) {
        if (level == null) {
            return null;
        }
        return new ScadaMount(stack, driveItem);
    }

    public static void registerMediaProvider() {
        MediaProvider provider = stack -> {
            if (stack.getItem() instanceof ScadaDriveItem driveItem) {
                return new ScadaDriveMedia(stack, driveItem);
            }
            return null;
        };
        ComputerCraftAPI.registerMediaProvider(provider);
    }
}