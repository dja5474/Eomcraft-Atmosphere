package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.Camera;
import net.minecraft.client.DeltaTracker;
import net.minecraft.client.renderer.GameRenderer;
import net.minecraft.client.renderer.LevelRenderer;
import net.minecraft.client.renderer.LightTexture;
import org.joml.Matrix4f;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(LevelRenderer.class)
abstract class LevelRendererMixin {
    @Inject(method = "renderLevel", at = @At("HEAD"))
    private void tracefx$beginLevel(DeltaTracker delta, boolean outline, Camera camera, GameRenderer renderer, LightTexture light,
                                    Matrix4f view, Matrix4f projection, CallbackInfo ci) {
        Pipeline.beginLevel(camera, delta.getGameTimeDeltaPartialTick(false), view, projection);
    }

    /** After the check for dimensions with a sky renderer of their own, which stays. */
    @Inject(method = "renderSky", at = @At(value = "INVOKE", target = "Ljava/lang/Runnable;run()V", ordinal = 0), cancellable = true)
    private void tracefx$sky(Matrix4f view, Matrix4f projection, float partial, Camera camera, boolean foggy, Runnable setupFog,
                             CallbackInfo ci) {
        if (Pipeline.drawSky(camera, partial, view, projection)) {
            ci.cancel();
        }
    }

    @Inject(method = "setSectionDirty(IIIZ)V", at = @At("HEAD"))
    private void tracefx$sectionChanged(int x, int y, int z, boolean important, CallbackInfo ci) {
        Pipeline.sectionChanged(x, y, z);
    }
}
