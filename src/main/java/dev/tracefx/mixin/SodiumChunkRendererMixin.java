package dev.tracefx.mixin;

import dev.tracefx.SodiumShaders;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Coerce;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Pseudo
@Mixin(targets = "net.caffeinemc.mods.sodium.client.render.chunk.ShaderChunkRenderer", remap = false)
abstract class SodiumChunkRendererMixin {
    /** Remembers which chunk layer the next shader source is for. */
    @Inject(method = "createShader", at = @At("HEAD"))
    private void tracefx$layer(String path, @Coerce Object options, CallbackInfoReturnable<?> cir) {
        SodiumShaders.beginLayer(options);
    }

    @Inject(method = "createShader", at = @At("RETURN"))
    private void tracefx$done(String path, @Coerce Object options, CallbackInfoReturnable<?> cir) {
        SodiumShaders.endLayer(cir.getReturnValue());
    }
}
