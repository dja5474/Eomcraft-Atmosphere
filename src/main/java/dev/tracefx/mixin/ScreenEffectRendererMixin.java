package dev.tracefx.mixin;

import com.mojang.blaze3d.vertex.PoseStack;
import dev.tracefx.Pipeline;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.ScreenEffectRenderer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(ScreenEffectRenderer.class)
abstract class ScreenEffectRendererMixin {
    /** The picture in front of the eyes under water. Trace has its own look there, and this would cover the depth. */
    @Inject(method = "renderWater", at = @At("HEAD"), cancellable = true)
    private static void tracefx$noWater(Minecraft mc, PoseStack pose, CallbackInfo ci) {
        if (Pipeline.drawing()) {
            ci.cancel();
        }
    }
}
