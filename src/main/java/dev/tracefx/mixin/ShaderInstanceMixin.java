package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import dev.tracefx.TraceShader;
import net.minecraft.client.renderer.ShaderInstance;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(ShaderInstance.class)
abstract class ShaderInstanceMixin {
    @Inject(method = "apply", at = @At("TAIL"))
    private void tracefx$outputs(CallbackInfo ci) {
        Pipeline.outputs((Object) this instanceof TraceShader trace ? trace.outputs : 1);
    }
}
