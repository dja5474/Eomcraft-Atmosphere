package dev.tracefx.mixin;

import dev.tracefx.Effects;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.NetherPortalBlock;
import net.minecraft.world.level.block.RenderShape;
import net.minecraft.world.level.block.state.BlockState;
import org.spongepowered.asm.mixin.Mixin;

/** Our own portal takes the place of the game's, which would show through it. */
@Mixin(NetherPortalBlock.class)
abstract class NetherPortalBlockMixin extends Block {
    private NetherPortalBlockMixin(Properties properties) {
        super(properties);
    }

    @Override
    protected RenderShape getRenderShape(BlockState state) {
        return Effects.hidesPortals() ? RenderShape.INVISIBLE : super.getRenderShape(state);
    }
}
