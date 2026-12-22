package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.CloudStatus;
import net.minecraft.client.Options;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Mixin(Options.class)
abstract class OptionsMixin {
    /** Trace draws its own clouds. */
    @Inject(method = "getCloudsType", at = @At("HEAD"), cancellable = true)
    private void tracefx$noClouds(CallbackInfoReturnable<CloudStatus> cir) {
        if (Pipeline.drawing()) {
            cir.setReturnValue(CloudStatus.OFF);
        }
    }
}
