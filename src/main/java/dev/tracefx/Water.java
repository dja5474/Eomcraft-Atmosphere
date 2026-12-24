package dev.tracefx;

import it.unimi.dsi.fastutil.longs.LongOpenHashSet;
import it.unimi.dsi.fastutil.longs.LongSet;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.BlockPos;
import net.minecraft.tags.FluidTags;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.LevelAccessor;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.chunk.ChunkAccess;
import net.minecraft.world.level.chunk.LevelChunkSection;

/** Knows whether any loaded chunk holds water. Without any, the passes that draw water have nothing to do. */
final class Water {
    /** Chunks that may hold water. Taking water away is only noticed when the chunk loads again. */
    private static final LongSet WET = new LongOpenHashSet();
    /** The chunks of Sable's moving structures come in ways of their own. */
    private static final boolean UNKNOWN = TraceFX.loaded("sable");
    private static LevelAccessor level;

    private Water() {
    }

    static boolean anywhere() {
        return UNKNOWN || !WET.isEmpty() || Options.on("WATER_ALL_TRANSLUCENT");
    }

    private static boolean water(BlockState state) {
        return state.getFluidState().is(FluidTags.WATER);
    }

    private static void enter(LevelAccessor now) {
        if (now != level) {
            level = now;
            WET.clear();
        }
    }

    static void loaded(LevelAccessor in, ChunkAccess chunk) {
        // In singleplayer the server's chunks also come by, on a thread of its own.
        if (!(in instanceof ClientLevel)) {
            return;
        }
        enter(in);
        long key = chunk.getPos().toLong();
        WET.remove(key);
        for (LevelChunkSection section : chunk.getSections()) {
            if (!section.hasOnlyAir() && section.maybeHas(Water::water)) {
                WET.add(key);
                return;
            }
        }
    }

    static void unloaded(LevelAccessor in, ChunkAccess chunk) {
        if (in instanceof ClientLevel && in == level) {
            WET.remove(chunk.getPos().toLong());
        }
    }

    static void blockChanged(LevelAccessor in, BlockPos pos, BlockState after) {
        if (water(after)) {
            enter(in);
            WET.add(ChunkPos.asLong(pos));
        }
    }
}
