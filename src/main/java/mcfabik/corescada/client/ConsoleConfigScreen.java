package mcfabik.corescada.client;

import mcfabik.corescada.network.SetConsoleTargetPayload;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphics;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.components.EditBox;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.core.BlockPos;
import net.minecraft.network.chat.Component;
import net.neoforged.neoforge.network.PacketDistributor;

public class ConsoleConfigScreen extends Screen {
    private final BlockPos pos;
    private final int initialId;
    private EditBox idInput;

    public ConsoleConfigScreen(BlockPos pos, int initialId) {
        super(Component.translatable("screen.corescada.console_config.title"));
        this.pos = pos;
        this.initialId = initialId;
    }

    public static void open(BlockPos pos, int currentId) {
        Minecraft.getInstance().setScreen(new ConsoleConfigScreen(pos, currentId));
    }

    @Override
    protected void init() {
        int centerX = this.width / 2;
        int centerY = this.height / 2;

        this.idInput = new EditBox(this.font, centerX - 90, centerY - 10, 180, 20,
                Component.translatable("screen.corescada.console_config.id_label"));
        this.idInput.setMaxLength(10);
        this.idInput.setFilter(value -> value.isEmpty() || value.matches("-?\\d*"));
        this.idInput.setValue(this.initialId >= 0 ? Integer.toString(this.initialId) : "");
        this.addRenderableWidget(this.idInput);
        this.setInitialFocus(this.idInput);

        this.addRenderableWidget(Button.builder(
                        Component.translatable("gui.done"),
                        button -> saveAndClose())
                .bounds(centerX - 90, centerY + 22, 86, 20)
                .build());

        this.addRenderableWidget(Button.builder(
                        Component.translatable("gui.cancel"),
                        button -> this.onClose())
                .bounds(centerX + 4, centerY + 22, 86, 20)
                .build());
    }

    private void saveAndClose() {
        String raw = this.idInput.getValue().trim();
        int parsedId = -1;
        if (!raw.isEmpty()) {
            try {
                parsedId = Integer.parseInt(raw);
            } catch (NumberFormatException ignored) {
                parsedId = -1;
            }
        }
        PacketDistributor.sendToServer(new SetConsoleTargetPayload(this.pos, parsedId));
        this.onClose();
    }

    @Override
    public void render(GuiGraphics guiGraphics, int mouseX, int mouseY, float partialTick) {
        this.renderBackground(guiGraphics, mouseX, mouseY, partialTick);
        super.render(guiGraphics, mouseX, mouseY, partialTick);

        int centerX = this.width / 2;
        int centerY = this.height / 2;
        guiGraphics.drawCenteredString(this.font, this.title, centerX, centerY - 40, 0xFFFFFF);
        guiGraphics.drawString(this.font,
                Component.translatable("screen.corescada.console_config.hint"),
                centerX - 90, centerY - 24, 0xA0A0A0, false);
    }

    @Override
    public boolean isPauseScreen() {
        return false;
    }
}