package mcfabik.corescada.item;

import mcfabik.corescada.registry.ModDataComponents;
import net.minecraft.ChatFormatting;
import net.minecraft.network.chat.Component;
import net.minecraft.world.item.Item;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.TooltipFlag;

import java.util.List;

public class ScadaDriveItem extends Item {
    private final String role;
    private final String defaultLabel;

    public ScadaDriveItem(String role, String defaultLabel, Properties properties) {
        super(properties);
        this.role = role;
        this.defaultLabel = defaultLabel;
    }

    public String getRole() {
        return role;
    }

    public String getDefaultLabel() {
        return defaultLabel;
    }

    public String getLuaResourcePath() {
        return "/assets/corescada/lua/" + role + ".lua";
    }

    @Override
    public Component getName(ItemStack stack) {
        String customLabel = stack.get(ModDataComponents.DRIVE_LABEL.get());
        if (customLabel != null && !customLabel.isBlank()) {
            return Component.literal(customLabel);
        }
        return super.getName(stack);
    }

    @Override
    public void appendHoverText(ItemStack stack, TooltipContext context, List<Component> tooltipComponents, TooltipFlag tooltipFlag) {
        tooltipComponents.add(Component.literal(defaultLabel).withStyle(ChatFormatting.GRAY));
        String cfg = stack.get(ModDataComponents.DRIVE_CONFIG.get());
        if (cfg != null && !cfg.isBlank()) {
            tooltipComponents.add(Component.literal("Configured").withStyle(ChatFormatting.GREEN));
        } else {
            tooltipComponents.add(Component.literal("Unconfigured (first boot setup)").withStyle(ChatFormatting.DARK_GRAY));
        }
    }
}