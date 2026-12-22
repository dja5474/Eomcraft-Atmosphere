package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.Camera;
import net.minecraft.client.renderer.FogRenderer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(FogRenderer.class)
abstract class FogRendererMixin {
    @Inject(method = "setupFog", at = @At("TAIL"))
    private static void tracefx$fog(Camera camera, FogRenderer.FogMode mode, float distance, boolean foggy, float partial, CallbackInfo ci) {
        if (mode == FogRenderer.FogMode.FOG_TERRAIN) {
            Pipeline.fog(camera, partial);
        }
    }
}
