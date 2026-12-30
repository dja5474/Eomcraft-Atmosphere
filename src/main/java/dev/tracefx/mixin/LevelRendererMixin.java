package dev.tracefx.mixin;

import com.mojang.blaze3d.vertex.PoseStack;
import dev.tracefx.Effects;
import dev.tracefx.Pipeline;
import net.minecraft.client.Camera;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.renderer.GameRenderer;
import net.minecraft.client.renderer.LevelRenderer;
import net.minecraft.client.renderer.LightTexture;
import net.minecraft.core.BlockPos;
import net.minecraft.core.particles.ParticleOptions;
import net.minecraft.core.particles.ParticleTypes;
import net.minecraft.world.level.BlockGetter;
import net.minecraft.world.level.block.state.BlockState;
import org.joml.Matrix4f;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyArg;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(LevelRenderer.class)
abstract class LevelRendererMixin {
    @Inject(method = "renderLevel", at = @At("HEAD"))
    private void tracefx$beginLevel(PoseStack pose, float partial, long nanos, boolean outline, Camera camera, GameRenderer renderer,
                                    LightTexture light, Matrix4f projection, CallbackInfo ci) {
        Effects.beginLevel(camera, partial, pose.last().pose(), projection);
        Pipeline.beginLevel(camera, partial, pose.last().pose(), projection);
    }

    /** After the check for dimensions with a sky renderer of their own, which stays. */
    @Inject(method = "renderSky", at = @At(value = "INVOKE", target = "Ljava/lang/Runnable;run()V", ordinal = 0), cancellable = true)
    private void tracefx$sky(PoseStack pose, Matrix4f projection, float partial, Camera camera, boolean foggy, Runnable setupFog,
                             CallbackInfo ci) {
        if (Pipeline.drawSky(camera, partial, pose.last().pose(), projection)) {
            ci.cancel();
        }
    }

    @Inject(method = "renderEndSky", at = @At("HEAD"), cancellable = true)
    private void tracefx$endSky(PoseStack pose, CallbackInfo ci) {
        if (Effects.endSky()) {
            ci.cancel();
        }
    }

    @Inject(method = "renderSnowAndRain", at = @At("HEAD"), cancellable = true)
    private void tracefx$weather(LightTexture light, float partial, double x, double y, double z, CallbackInfo ci) {
        if (Effects.replacesWeather()) {
            ci.cancel();
        } else {
            Pipeline.weather(true);
        }
    }

    @Inject(method = "renderSnowAndRain", at = @At("RETURN"))
    private void tracefx$weatherDone(LightTexture light, float partial, double x, double y, double z, CallbackInfo ci) {
        Pipeline.weather(false);
    }

    /**
     * Our rain brings splashes of its own. The smoke of drops on lava and fires stays. The splashes are moved out of the
     * distance in which the game makes particles, which gets along with other mods that change the same call.
     */
    @ModifyArg(method = "tickRain", index = 2, at = @At(value = "INVOKE",
            target = "Lnet/minecraft/client/multiplayer/ClientLevel;addParticle(Lnet/minecraft/core/particles/ParticleOptions;DDDDDD)V"))
    private double tracefx$splash(ParticleOptions particle, double x, double y, double z, double dx, double dy, double dz) {
        return particle == ParticleTypes.RAIN && Effects.replacesWeather() ? -1.0e6 : y;
    }

    @Inject(method = "blockChanged", at = @At("HEAD"))
    private void tracefx$blockChanged(BlockGetter level, BlockPos pos, BlockState before, BlockState after, int flags, CallbackInfo ci) {
        Effects.blockChanged(pos, before, after);
    }

    @Inject(method = "setSectionDirty(IIIZ)V", at = @At("HEAD"))
    private void tracefx$sectionChanged(int x, int y, int z, boolean important, CallbackInfo ci) {
        Pipeline.sectionChanged(x, y, z);
    }
}
