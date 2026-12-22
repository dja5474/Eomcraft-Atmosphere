package dev.tracefx.mixin;

import com.mojang.blaze3d.systems.RenderSystem;
import dev.tracefx.Pipeline;
import net.minecraft.client.Minecraft;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/**
 * Veil, which comes with Sable, draws the hand into a framebuffer of its own instead of clearing the depth of the world.
 * Trace tells the hand from the world by that depth and has other textures in the game's framebuffer, so while it draws
 * the hand takes the game's normal way.
 */
@Pseudo
@Mixin(targets = "foundry.veil.impl.client.render.pipeline.VeilFirstPersonRenderer", remap = false)
abstract class VeilFirstPersonMixin {
    @Unique
    private static boolean tracefx$skipped;

    @Inject(method = "bind(I)V", at = @At("HEAD"), cancellable = true, require = 0)
    private static void tracefx$bind(int mask, CallbackInfo ci) {
        tracefx$skipped = Pipeline.drawing();
        if (tracefx$skipped) {
            // Veil calls this in place of the game's own clear.
            RenderSystem.clear(mask, Minecraft.ON_OSX);
            ci.cancel();
        }
    }

    @Inject(method = "unbind()V", at = @At("HEAD"), cancellable = true, require = 0)
    private static void tracefx$unbind(CallbackInfo ci) {
        if (tracefx$skipped) {
            tracefx$skipped = false;
            ci.cancel();
        }
    }
}
