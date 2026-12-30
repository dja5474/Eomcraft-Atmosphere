package dev.tracefx.mixin;

import com.llamalad7.mixinextras.injector.ModifyReturnValue;
import dev.tracefx.SodiumShaders;
import net.minecraft.resources.ResourceLocation;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.injection.At;

/**
 * Comes before other mods, such as Chunks Fade In, which add their parts to the source. It must not end the method, or
 * theirs would never run.
 */
@Pseudo
@Mixin(priority = 500, targets = "net.caffeinemc.mods.sodium.client.gl.shader.ShaderLoader", remap = false)
abstract class SodiumShaderLoaderMixin {
    @ModifyReturnValue(method = "getShaderSource", at = @At("RETURN"))
    private static String tracefx$source(String original, ResourceLocation name) {
        String source = SodiumShaders.replace(name);
        return source != null ? source : original;
    }
}
