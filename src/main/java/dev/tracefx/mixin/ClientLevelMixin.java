package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.Direction;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** Trace shades the sides of blocks itself, by the direction of the sun. */
@Mixin(ClientLevel.class)
abstract class ClientLevelMixin {
    @Inject(method = "getShade(Lnet/minecraft/core/Direction;Z)F", at = @At("HEAD"), cancellable = true)
    private void tracefx$noShade(Direction side, boolean shade, CallbackInfoReturnable<Float> cir) {
        if (Pipeline.active()) {
            cir.setReturnValue(1.0f);
        }
    }

    @Inject(method = "getShade(FFFZ)F", at = @At("HEAD"), cancellable = true, remap = false)
    private void tracefx$noShade(float x, float y, float z, boolean shade, CallbackInfoReturnable<Float> cir) {
        if (Pipeline.active()) {
            cir.setReturnValue(1.0f);
        }
    }
}
