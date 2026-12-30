package dev.tracefx.mixin;

import java.nio.ByteBuffer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/**
 * The chunk vertices of Embeddium and Rubidium round their texture position, so a corner may end up on the texture next
 * to its own, and the shaders would take it for another block. This notes on which side of a corner its face lies, in
 * the material bits that are free.
 */
@Pseudo
@Mixin(targets = "me.jellysquid.mods.sodium.client.render.chunk.vertex.builder.ChunkMeshBufferBuilder", remap = false)
abstract class SodiumMeshBuilderMixin {
    /** Both compact formats have the material and the texture position at the same place. */
    private static final int MATERIAL = 6;
    private static final int U = 12;
    private static final int V = 14;

    @Shadow
    private ByteBuffer buffer;
    @Shadow
    private int count;
    @Shadow
    private int stride;

    @Inject(method = "push", at = @At("RETURN"))
    private void tracefx$inward(CallbackInfo ci) {
        // Other sizes are formats with exact positions, or the one of a shader pack.
        if (stride != 20 && stride != 16 || count < 4) {
            return;
        }
        int first = (count - 4) * stride;
        int u = 0;
        int v = 0;
        for (int i = 0; i < 4; i++) {
            u += Short.toUnsignedInt(buffer.getShort(first + i * stride + U));
            v += Short.toUnsignedInt(buffer.getShort(first + i * stride + V));
        }
        for (int i = 0; i < 4; i++) {
            int at = first + i * stride;
            int du = Integer.compare(u, Short.toUnsignedInt(buffer.getShort(at + U)) * 4);
            int dv = Integer.compare(v, Short.toUnsignedInt(buffer.getShort(at + V)) * 4);
            buffer.put(at + MATERIAL, (byte) (buffer.get(at + MATERIAL) & 7 | (du + 2) << 3 | (dv + 2) << 5));
        }
    }
}
