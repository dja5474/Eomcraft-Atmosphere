package dev.tracefx.mixin;

import com.mojang.blaze3d.vertex.PoseStack;
import dev.tracefx.Pipeline;
import net.minecraft.client.renderer.GameRenderer;
import org.joml.Matrix4f;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** The world starts and ends here. */
@Mixin(GameRenderer.class)
abstract class GameRendererMixin {
    @Inject(method = "renderLevel", at = @At("HEAD"))
    private void tracefx$begin(float partial, long nanos, PoseStack pose, CallbackInfo ci) {
        Pipeline.begin();
    }

    @Inject(method = "renderLevel", at = @At("TAIL"))
    private void tracefx$finish(float partial, long nanos, PoseStack pose, CallbackInfo ci) {
        Pipeline.finish();
    }

    @Inject(method = "getProjectionMatrix", at = @At("RETURN"))
    private void tracefx$projection(double fov, CallbackInfoReturnable<Matrix4f> cir) {
        Pipeline.projection(cir.getReturnValue());
    }
}
