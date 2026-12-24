package dev.tracefx;

import com.mojang.blaze3d.shaders.Uniform;
import com.mojang.blaze3d.vertex.VertexFormat;
import java.io.IOException;
import net.minecraft.client.renderer.ShaderInstance;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.server.packs.resources.ResourceProvider;

/** One of Trace's world shaders in the shape the game expects. */
public final class TraceShader extends ShaderInstance {
    /** How many of the four world buffers it writes. */
    public final int outputs;
    private final int hand;
    private final int blockEntities;
    private final int item;
    private final int stage;

    TraceShader(ResourceProvider provider, ResourceLocation name, VertexFormat format, int outputs) throws IOException {
        super(provider, name, format);
        this.outputs = outputs;
        Units.connect(getId());
        hand = Uniform.glGetUniformLocation(getId(), "tfxHand");
        blockEntities = Uniform.glGetUniformLocation(getId(), "tfxBlockEntities");
        item = Uniform.glGetUniformLocation(getId(), "currentRenderedItemId");
        stage = Uniform.glGetUniformLocation(getId(), "renderStage");
    }

    @Override
    public void apply() {
        super.apply();
        if (hand >= 0) {
            Uniform.uploadInteger(hand, Pipeline.phase() == Phase.HAND ? 1 : 0);
        }
        if (blockEntities >= 0) {
            Uniform.uploadInteger(blockEntities, Pipeline.phase() == Phase.BLOCK_ENTITIES ? 1 : 0);
        }
        if (item >= 0) {
            Uniform.uploadInteger(item, Pipeline.currentItem);
        }
        if (stage >= 0) {
            Uniform.uploadInteger(stage, Pipeline.skyStage);
        }
    }
}
