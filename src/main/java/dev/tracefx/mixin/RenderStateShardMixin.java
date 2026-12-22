package dev.tracefx.mixin;

import dev.tracefx.Pipeline;
import net.minecraft.client.renderer.RenderStateShard;
import net.minecraft.client.renderer.RenderType;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(RenderStateShard.class)
abstract class RenderStateShardMixin {
    @Inject(method = "setupRenderState", at = @At("TAIL"))
    private void tracefx$start(CallbackInfo ci) {
        tracefx$chunkLayer(true);
    }

    @Inject(method = "clearRenderState", at = @At("HEAD"))
    private void tracefx$end(CallbackInfo ci) {
        tracefx$chunkLayer(false);
    }

    @Unique
    private void tracefx$chunkLayer(boolean start) {
        if (!Pipeline.drawing() || !((Object) this instanceof RenderType type)) {
            return;
        }
        if (type == RenderType.translucent() || type == RenderType.tripwire()) {
            Pipeline.chunkLayer(true, start);
        } else if (type == RenderType.solid() || type == RenderType.cutoutMipped() || type == RenderType.cutout()) {
            Pipeline.chunkLayer(false, start);
        }
    }
}
