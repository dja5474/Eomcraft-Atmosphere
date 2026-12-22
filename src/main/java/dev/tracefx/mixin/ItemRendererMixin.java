package dev.tracefx.mixin;

import com.mojang.blaze3d.vertex.PoseStack;
import dev.tracefx.Pipeline;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.entity.ItemRenderer;
import net.minecraft.client.resources.model.BakedModel;
import net.minecraft.world.item.ItemDisplayContext;
import net.minecraft.world.item.ItemStack;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Torches, glowstone and the like shine when dropped or held. */
@Mixin(ItemRenderer.class)
abstract class ItemRendererMixin {
    @Inject(method = "render", at = @At("HEAD"))
    private void tracefx$glowStart(ItemStack stack, ItemDisplayContext context, boolean left, PoseStack pose, MultiBufferSource buffers,
                                   int light, int overlay, BakedModel model, CallbackInfo ci) {
        Pipeline.beginItem(stack, buffers);
    }

    @Inject(method = "render", at = @At("RETURN"))
    private void tracefx$glowEnd(ItemStack stack, ItemDisplayContext context, boolean left, PoseStack pose, MultiBufferSource buffers,
                                 int light, int overlay, BakedModel model, CallbackInfo ci) {
        Pipeline.endItem(buffers);
    }
}
