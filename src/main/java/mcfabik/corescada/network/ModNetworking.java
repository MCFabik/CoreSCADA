package mcfabik.corescada.network;

import mcfabik.corescada.CoreScada;
import net.neoforged.neoforge.network.event.RegisterPayloadHandlersEvent;
import net.neoforged.neoforge.network.registration.PayloadRegistrar;

public class ModNetworking {
    public static void registerPayloads(RegisterPayloadHandlersEvent event) {
        PayloadRegistrar registrar = event.registrar(CoreScada.MOD_ID).versioned("1");
        registrar.playToServer(
                SetConsoleTargetPayload.TYPE,
                SetConsoleTargetPayload.STREAM_CODEC,
                SetConsoleTargetPayload::handleOnServer
        );
    }
}