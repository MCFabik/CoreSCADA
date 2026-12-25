package mcfabik.corescada.network;

import mcfabik.corescada.CoreScada;
import mcfabik.corescada.blockentity.SlantedConsoleBlockEntity;
import net.minecraft.core.BlockPos;
import net.minecraft.network.RegistryFriendlyByteBuf;
import net.minecraft.network.chat.Component;
import net.minecraft.network.codec.ByteBufCodecs;
import net.minecraft.network.codec.StreamCodec;
import net.minecraft.network.protocol.common.custom.CustomPacketPayload;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.server.level.ServerPlayer;
import net.neoforged.neoforge.network.handling.IPayloadContext;

public record SetConsoleTargetPayload(BlockPos pos, int targetComputerId) implements CustomPacketPayload {
    public static final Type<SetConsoleTargetPayload> TYPE =
            new Type<>(ResourceLocation.fromNamespaceAndPath(CoreScada.MOD_ID, "set_console_target"));

    public static final StreamCodec<RegistryFriendlyByteBuf, SetConsoleTargetPayload> STREAM_CODEC = StreamCodec.composite(
            BlockPos.STREAM_CODEC, SetConsoleTargetPayload::pos,
            ByteBufCodecs.VAR_INT, SetConsoleTargetPayload::targetComputerId,
            SetConsoleTargetPayload::new
    );

    @Override
    public Type<? extends CustomPacketPayload> type() {
        return TYPE;
    }

    public static void handleOnServer(SetConsoleTargetPayload payload, IPayloadContext context) {
        context.enqueueWork(() -> {
            if (!(context.player() instanceof ServerPlayer player)) {
                return;
            }

            if (!player.level().isLoaded(payload.pos())) {
                return;
            }

            if (player.distanceToSqr(
                    payload.pos().getX() + 0.5,
                    payload.pos().getY() + 0.5,
                    payload.pos().getZ() + 0.5) > 64.0) {
                return;
            }

            if (player.level().getBlockEntity(payload.pos()) instanceof SlantedConsoleBlockEntity consoleBe) {
                int sanitizedId = Math.max(-1, payload.targetComputerId());
                consoleBe.setTargetComputerId(sanitizedId);
                player.displayClientMessage(
                        Component.translatable("message.corescada.target_saved", sanitizedId),
                        true
                );
            }
        });
    }
}