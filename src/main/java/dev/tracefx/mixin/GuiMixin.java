package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.gui.Gui;
import net.minecraft.client.gui.GuiGraphics;
import net.minecraft.world.entity.Entity;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(Gui.class)
abstract class GuiMixin {
    /** The game darkens the edges of the screen by the light around the player, on top of the finished picture. */
    @Inject(method = "renderVignette", at = @At("HEAD"), cancellable = true)
    private void tracefx$noVignette(GuiGraphics graphics, Entity entity, CallbackInfo ci) {
        if (Pipeline.active()) {
            ci.cancel();
        }
    }
}
