package dev.tracefx;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.EndPortalFrameBlock;
import net.minecraft.world.level.block.NetherPortalBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.chunk.LevelChunkSection;
import net.minecraft.world.phys.Vec3;

/** Finds the portal blocks around the camera and remembers where sparks fly. */
final class Portals {
    private static final int COLUMNS_PER_TICK = 200;
    private static final int LIMIT = 256;
    private static final double BURST_SECONDS = 1.6;

    /** A block of a Nether portal, with the place of its corner in the whole portal and half of the portal's size. */
    record Nether(BlockPos pos, boolean alongX, float u, float v, float halfWidth, float halfHeight) {
    }

    record Burst(BlockPos pos, double start, int count, boolean wide) {
    }

    static List<Nether> nether = List.of();
    static List<BlockPos> end = List.of();
    static final List<Burst> BURSTS = new ArrayList<>();
    private static boolean dirty = true;
    private static int wait;
    /** The next chunk of the round that is going on, or -1 between rounds. */
    private static int cursor = -1;
    private static int lastRadius;
    private static int centerX;
    private static int centerZ;
    private static final Map<BlockPos, Boolean> FOUND = new HashMap<>();
    private static final List<BlockPos> FLAT = new ArrayList<>();

    private Portals() {
    }

    static void clear() {
        nether = List.of();
        end = List.of();
        BURSTS.clear();
        dirty = true;
        cursor = -1;
    }

    static void tick(ClientLevel level, Vec3 camera, int radius, double now) {
        for (Iterator<Burst> it = BURSTS.iterator(); it.hasNext();) {
            double age = now - it.next().start;
            if (age > BURST_SECONDS || age < 0.0) {
                it.remove();
            }
        }
        if (dirty || cursor < 0 && --wait <= 0 || radius != lastRadius) {
            dirty = false;
            lastRadius = radius;
            cursor = 0;
            centerX = (int) Math.floor(camera.x) >> 4;
            centerZ = (int) Math.floor(camera.z) >> 4;
            FOUND.clear();
            FLAT.clear();
        }
        if (cursor >= 0) {
            scan(level, camera, radius);
        }
    }

    static void changed(BlockPos pos, BlockState before, BlockState after, double now) {
        boolean opened = after.is(Blocks.END_PORTAL) && !before.is(Blocks.END_PORTAL);
        if (opened || before.is(Blocks.END_PORTAL) || after.is(Blocks.NETHER_PORTAL) || before.is(Blocks.NETHER_PORTAL)) {
            dirty = true;
        }
        if (BURSTS.size() >= 32) {
            return;
        }
        if (opened) {
            BURSTS.add(new Burst(pos.immutable(), now, 14, true));
        } else if (eye(after) && before.is(Blocks.END_PORTAL_FRAME) && !eye(before)) {
            BURSTS.add(new Burst(pos.immutable(), now, 34, false));
        }
    }

    private static boolean eye(BlockState state) {
        return state.is(Blocks.END_PORTAL_FRAME) && state.getValue(EndPortalFrameBlock.HAS_EYE);
    }

    private static boolean portal(BlockState state) {
        return state.is(Blocks.NETHER_PORTAL) || state.is(Blocks.END_PORTAL);
    }

    /**
     * Looks through some more chunks. All of them count, up to the edge of view, because the game's own look is hidden for
     * every portal. The lists only change when a round is complete.
     */
    private static void scan(ClientLevel level, Vec3 camera, int radius) {
        int size = radius * 2 + 1;
        for (int i = 0; i < COLUMNS_PER_TICK && cursor < size * size; i++, cursor++) {
            LevelChunk chunk = level.getChunkSource().getChunkNow(centerX - radius + cursor % size, centerZ - radius + cursor / size);
            if (chunk != null) {
                scan(level, chunk);
            }
        }
        if (cursor < size * size) {
            return;
        }
        cursor = -1;
        wait = 20;
        FLAT.sort((a, b) -> Double.compare(a.distToCenterSqr(camera), b.distToCenterSqr(camera)));
        end = List.copyOf(FLAT.size() > LIMIT ? FLAT.subList(0, LIMIT) : FLAT);
        nether = group(FOUND);
    }

    private static void scan(ClientLevel level, LevelChunk chunk) {
        LevelChunkSection[] sections = chunk.getSections();
        for (int s = 0; s < sections.length; s++) {
            if (sections[s].hasOnlyAir() || !sections[s].maybeHas(Portals::portal)) {
                continue;
            }
            int y = level.getSectionYFromSectionIndex(s) << 4;
            for (int i = 0; i < 4096; i++) {
                BlockState state = sections[s].getBlockState(i & 15, i >> 8, i >> 4 & 15);
                if (portal(state)) {
                    BlockPos pos = new BlockPos(chunk.getPos().getMinBlockX() + (i & 15), y + (i >> 8), chunk.getPos().getMinBlockZ() + (i >> 4 & 15));
                    if (state.is(Blocks.END_PORTAL)) {
                        FLAT.add(pos);
                    } else {
                        FOUND.put(pos, state.getValue(NetherPortalBlock.AXIS) == Direction.Axis.X);
                    }
                }
            }
        }
    }

    /** Neighboring blocks become one portal with one swirl. */
    private static List<Nether> group(Map<BlockPos, Boolean> found) {
        List<Nether> out = new ArrayList<>();
        while (!found.isEmpty()) {
            Map.Entry<BlockPos, Boolean> first = found.entrySet().iterator().next();
            boolean alongX = first.getValue();
            List<BlockPos> blocks = new ArrayList<>();
            ArrayDeque<BlockPos> open = new ArrayDeque<>();
            open.add(first.getKey());
            found.remove(first.getKey());
            int minU = Integer.MAX_VALUE;
            int maxU = Integer.MIN_VALUE;
            int minV = Integer.MAX_VALUE;
            int maxV = Integer.MIN_VALUE;
            while (!open.isEmpty()) {
                BlockPos pos = open.poll();
                blocks.add(pos);
                int u = alongX ? pos.getX() : pos.getZ();
                minU = Math.min(minU, u);
                maxU = Math.max(maxU, u);
                minV = Math.min(minV, pos.getY());
                maxV = Math.max(maxV, pos.getY());
                for (BlockPos next : List.of(pos.above(), pos.below(), alongX ? pos.east() : pos.south(), alongX ? pos.west() : pos.north())) {
                    Boolean axis = found.get(next);
                    if (axis != null && axis == alongX) {
                        found.remove(next);
                        open.add(next);
                    }
                }
            }
            float halfU = (maxU - minU + 1) * 0.5f;
            float halfV = (maxV - minV + 1) * 0.5f;
            for (BlockPos pos : blocks) {
                int u = alongX ? pos.getX() : pos.getZ();
                out.add(new Nether(pos, alongX, u - minU - halfU, pos.getY() - minV - halfV, halfU, halfV));
            }
        }
        return out;
    }
}
