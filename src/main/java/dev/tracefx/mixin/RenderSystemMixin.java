package dev.tracefx.mixin;

import com.mojang.blaze3d.systems.RenderSystem;
import dev.tracefx.Pipeline;
import java.util.function.Supplier;
import net.minecraft.client.renderer.ShaderInstance;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(value = RenderSystem.class, remap = false)
abstract class RenderSystemMixin {
    @Shadow
    private static ShaderInstance shader;

    /** Hands out Trace's version of a world shader. */
    @Inject(method = "setShader", at = @At("TAIL"))
    private static void tracefx$replace(Supplier<ShaderInstance> supplier, CallbackInfo ci) {
        ShaderInstance replacement = Pipeline.replace(shader);
        if (replacement != null) {
            shader = replacement;
        }
    }
}
