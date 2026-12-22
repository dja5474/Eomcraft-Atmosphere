package dev.tracefx.mixin;

import com.mojang.blaze3d.vertex.PoseStack;
import dev.tracefx.Options;
import dev.tracefx.Pipeline;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.entity.EntityRenderDispatcher;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.level.LevelReader;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(EntityRenderDispatcher.class)
abstract class EntityRenderDispatcherMixin {
    /** The round blob under entities, which would double the real shadows. */
    @Inject(method = "renderShadow", at = @At("HEAD"), cancellable = true)
    private static void tracefx$noBlob(PoseStack pose, MultiBufferSource buffers, Entity entity, float strength, float partial,
                                       LevelReader level, float size, CallbackInfo ci) {
        if (Pipeline.drawing() && Options.on("SHADOWS")) {
            ci.cancel();
        }
    }
}
