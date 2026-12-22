package dev.tracefx;

import java.nio.IntBuffer;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.BlockPos;
import net.minecraft.tags.FluidTags;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.chunk.LevelChunkSection;
import net.minecraft.world.phys.Vec3;

/** Finds the still, open lava around the camera and lets bubbles rise from it. */
final class Lava {
    static final int CHUNKS = 6;
    /** How far down from the top of its block still lava ends. */
    static final float TOP = 8.0f / 9.0f;
    private static final int INTS = 4;
    private static final int BUBBLES = 72;
    private static final int BUBBLE_REACH = 36;
    private static final int[] NOTHING = new int[0];

    /** A bubble grows for its life, then bursts. Without a size only a ring runs over the lava. */
    record Bubble(double x, double y, double z, double start, float life, float size, int seed) {
        static final float BURST = 1.5f;
    }

    static final List<Bubble> LIST = new ArrayList<>();
    /** For every chunk its rows of lava: x, y, z of the first block and how many follow to the east. */
    private static final Map<Long, int[]> ROWS = new HashMap<>();
    private static final Set<Long> DIRTY = new HashSet<>();
    private static final ArrayDeque<Long> ROUND = new ArrayDeque<>();
    private static final RandomSource RANDOM = RandomSource.create();
    private static long center = ChunkPos.INVALID_CHUNK_POS;
    private static float due;
    /** The rows have changed since they were last sent to the graphics card. */
    static boolean changed;
    /** Blocks of open lava around the camera. */
    static int blocks;

    private Lava() {
    }

    static void clear() {
        ROWS.clear();
        DIRTY.clear();
        ROUND.clear();
        LIST.clear();
        center = ChunkPos.INVALID_CHUNK_POS;
        blocks = 0;
        changed = true;
    }

    static void blockChanged(BlockPos pos, BlockState before, BlockState after) {
        // A block on top of lava also matters, which can belong to no fluid at all.
        if (before.getFluidState() != after.getFluidState() || before.isAir() != after.isAir()) {
            DIRTY.add(ChunkPos.asLong(pos));
        }
    }

    static void tick(ClientLevel level, Vec3 camera, double now, float amount) {
        int cx = (int) Math.floor(camera.x) >> 4;
        int cz = (int) Math.floor(camera.z) >> 4;
        long here = ChunkPos.asLong(cx, cz);
        if (here != center) {
            center = here;
            changed |= ROWS.keySet().removeIf(key -> outside(key, cx, cz));
            ROUND.clear();
        }
        DIRTY.removeIf(key -> outside(key, cx, cz));
        int scans = 0;
        for (Long key : List.copyOf(DIRTY)) {
            if (scans++ >= 4) {
                break;
            }
            DIRTY.remove(key);
            update(level, key);
        }
        if (ROUND.isEmpty()) {
            // From the middle outwards. The rounds go on forever, because chunks also load without a word.
            List<Long> keys = new ArrayList<>();
            for (int x = -CHUNKS; x <= CHUNKS; x++) {
                for (int z = -CHUNKS; z <= CHUNKS; z++) {
                    keys.add(ChunkPos.asLong(cx + x, cz + z));
                }
            }
            keys.sort((a, b) -> Integer.compare(distance(a, cx, cz), distance(b, cx, cz)));
            ROUND.addAll(keys);
        }
        while (scans < 4 && !ROUND.isEmpty()) {
            long key = ROUND.poll();
            // Known chunks are only looked at now and then.
            scans += ROWS.containsKey(key) ? 2 : 1;
            update(level, key);
        }

        LIST.removeIf(bubble -> now - bubble.start > bubble.life + Bubble.BURST || now < bubble.start);
        due = blocks == 0 ? 0.0f : Math.min(due + 1.5f * amount, 8.0f);
        for (; due >= 1.0f; due--) {
            if (LIST.size() < BUBBLES) {
                spawn(camera, now);
            }
        }
    }

    private static int distance(long key, int cx, int cz) {
        int x = ChunkPos.getX(key) - cx;
        int z = ChunkPos.getZ(key) - cz;
        return x * x + z * z;
    }

    private static boolean outside(long key, int cx, int cz) {
        return Math.abs(ChunkPos.getX(key) - cx) > CHUNKS || Math.abs(ChunkPos.getZ(key) - cz) > CHUNKS;
    }

    /** Tries one place. Small pools are hit less often, so big lakes are busier. */
    private static void spawn(Vec3 camera, double now) {
        double x = camera.x + (RANDOM.nextDouble() * 2.0 - 1.0) * BUBBLE_REACH;
        double z = camera.z + (RANDOM.nextDouble() * 2.0 - 1.0) * BUBBLE_REACH;
        int bx = (int) Math.floor(x);
        int bz = (int) Math.floor(z);
        int[] rows = ROWS.get(ChunkPos.asLong(bx >> 4, bz >> 4));
        if (rows == null) {
            return;
        }
        for (int i = 0; i < rows.length; i += INTS) {
            if (rows[i + 2] == bz && bx >= rows[i] && bx < rows[i] + rows[i + 3] && Math.abs(rows[i + 1] - camera.y) < 48) {
                float pick = RANDOM.nextFloat();
                float size = pick < 0.3f ? 0.0f : pick < 0.92f ? 0.12f + 0.24f * RANDOM.nextFloat() : 0.48f + 0.27f * RANDOM.nextFloat();
                LIST.add(new Bubble(x, rows[i + 1] + TOP, z, now, size == 0.0f ? 0.0f : 0.9f + 2.4f * size + RANDOM.nextFloat(), size,
                        RANDOM.nextInt(65536)));
                return;
            }
        }
    }

    private static void update(ClientLevel level, long key) {
        LevelChunk chunk = level.getChunkSource().getChunkNow(ChunkPos.getX(key), ChunkPos.getZ(key));
        int[] rows = chunk == null ? null : scan(level, chunk);
        int[] old = rows == null ? ROWS.remove(key) : ROWS.put(key, rows);
        if (!Arrays.equals(old == null ? NOTHING : old, rows == null ? NOTHING : rows)) {
            changed = true;
        }
    }

    private static boolean lava(BlockState state) {
        return state.getFluidState().is(FluidTags.LAVA);
    }

    private static int[] scan(ClientLevel level, LevelChunk chunk) {
        IntBuffer out = null;
        LevelChunkSection[] sections = chunk.getSections();
        for (int s = 0; s < sections.length; s++) {
            LevelChunkSection section = sections[s];
            if (section.hasOnlyAir() || !section.maybeHas(Lava::lava)) {
                continue;
            }
            LevelChunkSection next = s + 1 < sections.length ? sections[s + 1] : null;
            int bottom = level.getSectionYFromSectionIndex(s) << 4;
            for (int y = 0; y < 16; y++) {
                for (int z = 0; z < 16; z++) {
                    int run = 0;
                    for (int x = 0; x <= 16; x++) {
                        if (x < 16 && open(section, next, x, y, z)) {
                            run++;
                        } else if (run > 0) {
                            if (out == null) {
                                out = IntBuffer.allocate(256 * INTS);
                            } else if (!out.hasRemaining()) {
                                out = IntBuffer.allocate(out.capacity() * 2).put(out.flip());
                            }
                            out.put(chunk.getPos().getMinBlockX() + x - run).put(bottom + y).put(chunk.getPos().getMinBlockZ() + z).put(run);
                            run = 0;
                        }
                    }
                }
            }
        }
        return out == null ? NOTHING : Arrays.copyOf(out.array(), out.position());
    }

    private static boolean open(LevelChunkSection section, LevelChunkSection next, int x, int y, int z) {
        BlockState state = section.getBlockState(x, y, z);
        if (!lava(state) || !state.getFluidState().isSource()) {
            return false;
        }
        BlockState above = y < 15 ? section.getBlockState(x, y + 1, z) : next == null ? null : next.getBlockState(x, 0, z);
        return above == null || !lava(above) && !above.canOcclude();
    }

    /** All rows after each other. */
    static int[] rows() {
        int size = 0;
        for (int[] rows : ROWS.values()) {
            size += rows.length;
        }
        int[] all = new int[size];
        int at = 0;
        blocks = 0;
        for (int[] rows : ROWS.values()) {
            System.arraycopy(rows, 0, all, at, rows.length);
            at += rows.length;
            for (int i = 3; i < rows.length; i += INTS) {
                blocks += rows[i];
            }
        }
        return all;
    }
}
