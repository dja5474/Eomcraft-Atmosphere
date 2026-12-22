package dev.tracefx.mixin;

import com.mojang.blaze3d.platform.GlStateManager;
import dev.tracefx.Pipeline;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(value = GlStateManager.class, remap = false)
abstract class GlStateManagerMixin {
    @Inject(method = "_glBindFramebuffer", at = @At("TAIL"))
    private static void tracefx$bound(int target, int framebuffer, CallbackInfo ci) {
        Pipeline.onBindFramebuffer(target, framebuffer);
    }
}
