package mcfabik.corescada.blockentity;

import mcfabik.corescada.CoreScada;
import mcfabik.corescada.registry.ModBlockEntities;
import net.minecraft.core.BlockPos;
import net.minecraft.core.HolderLookup;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.network.Connection;
import net.minecraft.network.chat.Component;
import net.minecraft.network.protocol.Packet;
import net.minecraft.network.protocol.game.ClientGamePacketListener;
import net.minecraft.network.protocol.game.ClientboundBlockEntityDataPacket;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.world.MenuProvider;
import net.minecraft.world.entity.player.Inventory;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.inventory.AbstractContainerMenu;
import net.minecraft.world.inventory.MenuConstructor;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.level.block.entity.BlockEntity;
import net.minecraft.world.level.block.state.BlockState;
import org.jetbrains.annotations.Nullable;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;

public class SlantedConsoleBlockEntity extends BlockEntity {
    private static final String TAG_TARGET_COMPUTER_ID = "TargetComputerId";
    private static final int SEARCH_RADIUS = 32;

    private int targetComputerId = -1;

    public SlantedConsoleBlockEntity(BlockPos pos, BlockState blockState) {
        super(ModBlockEntities.SLANTED_CONSOLE.get(), pos, blockState);
    }

    public int getTargetComputerId() {
        return targetComputerId;
    }

    public void setTargetComputerId(int targetComputerId) {
        this.targetComputerId = targetComputerId;
        setChanged();
        if (level != null && !level.isClientSide) {
            level.sendBlockUpdated(worldPosition, getBlockState(), getBlockState(), 3);
        }
    }

    public boolean openLinkedTerminal(ServerPlayer player) {
        if (targetComputerId < 0 || !(level instanceof ServerLevel serverLevel)) {
            return false;
        }

        BlockEntity foundBe = findLoadedComputerBlockEntity(serverLevel, targetComputerId);
        if (foundBe == null) {
            player.displayClientMessage(
                    Component.translatable("message.corescada.computer_not_found", targetComputerId),
                    true
            );
            return false;
        }

        Object serverComputer = getServerComputerOrNull(foundBe);
        wakeComputer(serverComputer);

        if (tryOpenCcComputerMenu(player, foundBe, serverComputer)) {
            return true;
        }

        if (foundBe instanceof MenuProvider menuProvider) {
            player.openMenu(menuProvider, buf -> buf.writeBlockPos(foundBe.getBlockPos()));
            return true;
        }

        if (serverComputer instanceof MenuProvider computerMenuProvider) {
            player.openMenu(computerMenuProvider);
            return true;
        }

        CoreScada.LOGGER.info(
                "No MenuProvider for computer #{}: be={}, serverComputer={}",
                targetComputerId,
                foundBe.getClass().getName(),
                serverComputer != null ? serverComputer.getClass().getName() : "null"
        );

        player.displayClientMessage(
                Component.translatable("message.corescada.computer_linked", targetComputerId),
                true
        );
        return false;
    }

    private boolean tryOpenCcComputerMenu(ServerPlayer player, BlockEntity computerBe, @Nullable Object serverComputer) {
        if (serverComputer == null) {
            return false;
        }
        try {
            Class<?> containerDataClass = Class.forName(
                    "dan200.computercraft.shared.network.container.ComputerContainerData"
            );
            Object containerData = createComputerContainerData(containerDataClass, serverComputer);
            if (containerData == null) {
                return false;
            }

            Class<?> platformHelperClass = Class.forName(
                    "dan200.computercraft.shared.platform.PlatformHelper"
            );
            Object platformHelper = platformHelperClass.getMethod("get").invoke(null);

            Method createMenu = computerBe.getClass().getMethod(
                    "createMenu",
                    int.class,
                    Inventory.class,
                    Player.class
            );

            MenuConstructor constructor = (containerId, inv, p) -> {
                try {
                    return (AbstractContainerMenu) createMenu.invoke(computerBe, containerId, inv, p);
                } catch (ReflectiveOperationException e) {
                    throw new RuntimeException(e);
                }
            };

            Component displayName = (computerBe instanceof MenuProvider mp)
                    ? mp.getDisplayName()
                    : Component.literal("Computer");

            for (Method m : platformHelperClass.getMethods()) {
                if (m.getName().equals("openMenu") && m.getParameterCount() == 4) {
                    m.invoke(platformHelper, player, displayName, constructor, containerData);
                    return true;
                }
            }
            return false;
        } catch (ReflectiveOperationException | RuntimeException e) {
            CoreScada.LOGGER.debug("Failed opening CC:Tweaked ComputerContainerData menu", e);
            return false;
        }
    }

    @Nullable
    private static Object createComputerContainerData(Class<?> containerDataClass, Object serverComputer) {
        for (Constructor<?> ctor : containerDataClass.getConstructors()) {
            Class<?>[] params = ctor.getParameterTypes();
            if (params.length == 2
                    && params[0].isAssignableFrom(serverComputer.getClass())
                    && params[1].isAssignableFrom(ItemStack.class)) {
                try {
                    return ctor.newInstance(serverComputer, ItemStack.EMPTY);
                } catch (ReflectiveOperationException e) {
                    CoreScada.LOGGER.debug("Failed creating ComputerContainerData", e);
                }
            }
        }
        return null;
    }

    @Nullable
    private BlockEntity findLoadedComputerBlockEntity(ServerLevel level, int wantedId) {
        BlockPos origin = worldPosition;
        for (BlockPos pos : BlockPos.betweenClosed(
                origin.offset(-SEARCH_RADIUS, -SEARCH_RADIUS, -SEARCH_RADIUS),
                origin.offset(SEARCH_RADIUS, SEARCH_RADIUS, SEARCH_RADIUS))) {
            if (!level.isLoaded(pos)) {
                continue;
            }
            BlockEntity be = level.getBlockEntity(pos);
            if (be == null) {
                continue;
            }
            Integer id = readComputerId(be);
            if (id != null && id == wantedId) {
                return be;
            }
        }
        return null;
    }

    @Nullable
    private static Integer readComputerId(BlockEntity be) {
        try {
            Method getId = be.getClass().getMethod("getComputerID");
            Object id = getId.invoke(be);
            if (id instanceof Integer i && i >= 0) {
                return i;
            }
        } catch (ReflectiveOperationException ignored) {
        }

        Object serverComputer = getServerComputerOrNull(be);
        if (serverComputer == null) {
            return null;
        }
        try {
            Method getId = serverComputer.getClass().getMethod("getID");
            Object id = getId.invoke(serverComputer);
            return (id instanceof Integer i) ? i : null;
        } catch (ReflectiveOperationException ignored) {
            return null;
        }
    }

    @Nullable
    private static Object getServerComputerOrNull(BlockEntity computerBe) {
        try {
            return computerBe.getClass().getMethod("getServerComputer").invoke(computerBe);
        } catch (ReflectiveOperationException ignored) {
            return null;
        }
    }

    private static void wakeComputer(@Nullable Object serverComputer) {
        if (serverComputer == null) {
            return;
        }
        try {
            serverComputer.getClass().getMethod("turnOn").invoke(serverComputer);
        } catch (ReflectiveOperationException e) {
            CoreScada.LOGGER.debug("Could not wake CC:Tweaked computer", e);
        }
    }

    @Override
    protected void saveAdditional(CompoundTag tag, HolderLookup.Provider registries) {
        super.saveAdditional(tag, registries);
        tag.putInt(TAG_TARGET_COMPUTER_ID, targetComputerId);
    }

    @Override
    protected void loadAdditional(CompoundTag tag, HolderLookup.Provider registries) {
        super.loadAdditional(tag, registries);
        this.targetComputerId = tag.contains(TAG_TARGET_COMPUTER_ID) ? tag.getInt(TAG_TARGET_COMPUTER_ID) : -1;
    }

    @Override
    public CompoundTag getUpdateTag(HolderLookup.Provider registries) {
        CompoundTag tag = new CompoundTag();
        saveAdditional(tag, registries);
        return tag;
    }

    @Nullable
    @Override
    public Packet<ClientGamePacketListener> getUpdatePacket() {
        return ClientboundBlockEntityDataPacket.create(this);
    }

    @Override
    public void onDataPacket(Connection net, ClientboundBlockEntityDataPacket pkt, HolderLookup.Provider registries) {
        CompoundTag tag = pkt.getTag();
        if (tag != null) {
            loadAdditional(tag, registries);
        }
    }
}