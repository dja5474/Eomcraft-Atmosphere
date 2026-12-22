package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.Minecraft;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Mixin(Minecraft.class)
abstract class MinecraftMixin {
    /** The separate buffers of "Fabulous" graphics do not fit with Trace, it behaves like "Fancy". */
    @Inject(method = "useShaderTransparency", at = @At("HEAD"), cancellable = true)
    private static void tracefx$notFabulous(CallbackInfoReturnable<Boolean> cir) {
        if (Pipeline.active()) {
            cir.setReturnValue(false);
        }
    }
}
