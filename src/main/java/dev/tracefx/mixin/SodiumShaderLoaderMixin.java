package dev.tracefx.mixin;

import dev.tracefx.SodiumShaders;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.Charset;
import net.minecraft.resources.ResourceLocation;
import org.apache.commons.io.IOUtils;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Redirect;

/**
 * Comes before other mods, such as Chunks Fade In, which add their parts to the source. It must not end the method, or
 * theirs would never run.
 */
@Pseudo
@Mixin(priority = 500, targets = "me.jellysquid.mods.sodium.client.gl.shader.ShaderLoader", remap = false)
abstract class SodiumShaderLoaderMixin {
    @Redirect(method = "getShaderSource", at = @At(value = "INVOKE",
            target = "Lorg/apache/commons/io/IOUtils;toString(Ljava/io/InputStream;Ljava/nio/charset/Charset;)Ljava/lang/String;"))
    private static String tracefx$source(InputStream in, Charset charset, ResourceLocation name) throws IOException {
        String source = SodiumShaders.replace(name);
        return source != null ? source : IOUtils.toString(in, charset);
    }
}
