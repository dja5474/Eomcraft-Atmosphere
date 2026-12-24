package dev.tracefx;

import static org.lwjgl.opengl.GL12C.*;
import static org.lwjgl.opengl.GL15C.*;
import static org.lwjgl.opengl.GL30C.*;
import static org.lwjgl.opengl.GL43C.GL_SHADER_STORAGE_BUFFER;

import dev.tracefx.gl.Tex;
import it.unimi.dsi.fastutil.objects.Reference2IntOpenHashMap;
import java.nio.ByteBuffer;
import java.nio.IntBuffer;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import net.minecraft.client.Minecraft;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.renderer.ItemBlockRenderTypes;
import net.minecraft.client.renderer.RenderType;
import net.minecraft.client.renderer.block.model.BakedQuad;
import net.minecraft.client.renderer.texture.TextureAtlasSprite;
import net.minecraft.client.resources.model.BakedModel;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.core.SectionPos;
import net.minecraft.tags.FluidTags;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.EmptyBlockGetter;
import net.minecraft.world.level.block.FlowerPotBlock;
import net.minecraft.world.level.block.RenderShape;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.chunk.ChunkAccess;
import net.minecraft.world.level.chunk.LevelChunkSection;
import net.minecraft.world.level.chunk.status.ChunkStatus;
import net.minecraft.world.level.material.FluidState;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.phys.Vec3;
import org.lwjgl.system.MemoryUtil;

/**
 * The blocks around the camera in a 3D texture. The sun shadows and the ground height map are traced through it, so the
 * world does not have to be drawn a second time from the sun and any chunk renderer works.
 */
public final class VoxelGrid {
    private static final int SX = 16;
    private static final int SY = 8;
    private static final int SZ = 16;
    private static final int RECORD_INTS = 16;
    private static final int MAX_BOXES = 12;
    private static final int MAX_RECORDS = 65535;
    private static final long BUDGET_NANOS = 2_000_000L;
    /** How often the grid is looked through when no change was reported. */
    private static final long LOOK_NANOS = 16_000_000L;
    public static final int RECORD_BINDING = 7;

    private static final int KIND_CUBE = 1;
    private static final int KIND_BOXES = 2;
    private static final int KIND_CROSS = 3;
    private static final int KIND_CUTOUT = 4;
    private static final int FLAG_LEAVES = 1 << 8;
    private static final int FLAG_PLANT = 1 << 9;
    private static final int FLAG_BLOCK_ENTITY = 1 << 10;
    private static final int FLAG_TRANSLUCENT = 1 << 11;
    private static final int FLAG_NO_GROUND = 1 << 12;
    private static final int FLAG_SAND = 1 << 13;
    private static final int FLAG_GLOWS = 1 << 14;
    private static final int WORD_FLUID_SHIFT = 16;
    private static final int WORD_WATER = 1 << 20;
    private static final int WORD_POTTED = 1 << 21;

    private static final long NONE = Long.MIN_VALUE;
    private final long[] held = new long[SX * SY * SZ];
    private final boolean[] dirty = new boolean[SX * SY * SZ];
    /** A hash of what the texture holds in each section, or 0. */
    private final long[] content = new long[SX * SY * SZ];
    private final byte[] filled = new byte[SX * SY * SZ];
    private boolean anyDirty;
    private boolean unfinished;
    private long center = NONE;
    private long looked;
    private final Reference2IntOpenHashMap<BlockState> records = new Reference2IntOpenHashMap<>();
    private final RandomSource random = RandomSource.create(42L);
    private final Tex voxels = Tex.create3D(GL_R32UI, SX * 16, SY * 16, SZ * 16, false);
    private final Tex sections = Tex.create3D(GL_R8UI, SX, SY, SZ, false);
    /** Without storage buffers the records lie in a texture: four texels each, a fixed number to a row. */
    private static final int RECORDS_PER_ROW = 256;
    private final Tex recordTexture = TraceFX.PLAIN
            ? Tex.create2D(GL_RGBA32UI, RECORDS_PER_ROW * RECORD_INTS / 4, (MAX_RECORDS + 1) / RECORDS_PER_ROW, false) : null;
    private final IntBuffer upload = MemoryUtil.memAllocInt(4096);
    private final ByteBuffer flag = MemoryUtil.memAlloc(4);
    private final int[] order;
    private IntBuffer recordData = MemoryUtil.memCallocInt(1024 * RECORD_INTS);
    private int recordCount = 1;
    private int uploadedRecords;
    private int buffer;
    private int cursor;
    private int refresh;
    private int revision;
    private ClientLevel level;

    public VoxelGrid() {
        Arrays.fill(held, NONE);
        records.defaultReturnValue(-1);
        sections.clear();
        // Offsets from the camera section, nearest first.
        List<int[]> offsets = new ArrayList<>();
        for (int y = -SY / 2; y < SY / 2; y++) {
            for (int z = -SZ / 2; z < SZ / 2; z++) {
                for (int x = -SX / 2; x < SX / 2; x++) {
                    offsets.add(new int[] {x, y, z});
                }
            }
        }
        offsets.sort(java.util.Comparator.comparingInt(o -> o[0] * o[0] + o[1] * o[1] + o[2] * o[2]));
        order = new int[offsets.size() * 3];
        for (int i = 0; i < offsets.size(); i++) {
            System.arraycopy(offsets.get(i), 0, order, i * 3, 3);
        }
    }

    public Tex voxels() {
        return voxels;
    }

    public Tex sections() {
        return sections;
    }

    /** The block shapes as a texture, or null where they are in a storage buffer. */
    public Tex records() {
        return recordTexture;
    }

    /** Changes whenever any block in the grid changed. */
    public int revision() {
        return revision;
    }

    private static int slot(int x, int y, int z) {
        return (y & SY - 1) * SX * SZ + (z & SZ - 1) * SX + (x & SX - 1);
    }

    /** The world position of the grid's lowest corner. */
    static Vec3 corner(BlockPos camera) {
        return new Vec3(((camera.getX() >> 4) - SX / 2) * 16.0, ((camera.getY() >> 4) - SY / 2) * 16.0,
                ((camera.getZ() >> 4) - SZ / 2) * 16.0);
    }

    public void markDirty(int x, int y, int z) {
        int slot = slot(x, y, z);
        if (held[slot] == SectionPos.asLong(x, y, z)) {
            dirty[slot] = true;
            anyDirty = true;
        }
    }

    /** Forgets everything, for a new world, new models or new block numbers. */
    public void reset() {
        Arrays.fill(held, NONE);
        Arrays.fill(content, 0L);
        Arrays.fill(filled, (byte) 0);
        anyDirty = true;
        records.clear();
        recordCount = 1;
        uploadedRecords = 0;
        MemoryUtil.memSet(recordData, 0);
        sections.clear();
        revision++;
    }

    /** Copies changed sections, nearest first, within a small time budget. The caller keeps the GL state. */
    public void update(ClientLevel current, BlockPos camera, boolean unlimited) {
        if (level != current) {
            level = current;
            reset();
        }
        int cx = camera.getX() >> 4;
        int cy = camera.getY() >> 4;
        int cz = camera.getZ() >> 4;
        FrameUniforms.set("tfxGridMin", (cx - SX / 2) * 16 - (int) FrameState.shiftX, (cy - SY / 2) * 16,
                (cz - SZ / 2) * 16 - (int) FrameState.shiftZ);
        long now = System.nanoTime();
        long here = SectionPos.asLong(cx, cy, cz);
        if (here == center && !anyDirty && !unfinished && now - looked < LOOK_NANOS) {
            uploadRecords();
            return;
        }
        center = here;
        anyDirty = false;
        unfinished = false;
        looked = now;
        long end = now + (unlimited ? 2_000_000_000L : BUDGET_NANOS);
        int count = SX * SY * SZ;
        // One section each time is read again in any case, in case a change was not reported.
        refresh = (refresh + 1) % count;
        for (int i = 0; i < count; i++) {
            int x = cx + order[i * 3];
            int y = cy + order[i * 3 + 1];
            int z = cz + order[i * 3 + 2];
            int slot = slot(x, y, z);
            long key = SectionPos.asLong(x, y, z);
            if (held[slot] == key && !dirty[slot] && i != refresh) {
                continue;
            }
            if (System.nanoTime() > end) {
                unfinished = true;
                if (held[slot] != key && held[slot] != NONE) {
                    // Old blocks from the other side of the grid must not cast shadows here.
                    held[slot] = NONE;
                    setSection(x, y, z, 0);
                }
                continue;
            }
            copy(x, y, z, slot, key);
        }
        uploadRecords();
    }

    private void copy(int x, int y, int z, int slot, long key) {
        ChunkAccess chunk = level.getChunk(x, z, ChunkStatus.FULL, false);
        if (chunk == null) {
            if (held[slot] != NONE) {
                held[slot] = NONE;
                setSection(x, y, z, 0);
            }
            return;
        }
        boolean same = held[slot] == key;
        held[slot] = key;
        dirty[slot] = false;
        int index = chunk.getSectionIndexFromSectionY(y);
        LevelChunkSection section = index >= 0 && index < chunk.getSectionsCount() ? chunk.getSection(index) : null;
        if (section == null || section.hasOnlyAir()) {
            setSection(x, y, z, 0);
            return;
        }
        BlockState last = null;
        int word = 0;
        boolean any = false;
        long hash = 1125899906842597L;
        // In the order of a 3D texture: x runs fastest, then y, then z.
        for (int bz = 0, at = 0; bz < 16; bz++) {
            for (int by = 0; by < 16; by++) {
                for (int bx = 0; bx < 16; bx++, at++) {
                    BlockState state = section.getBlockState(bx, by, bz);
                    if (state != last) {
                        last = state;
                        word = word(state);
                    }
                    any |= word != 0;
                    hash = (hash ^ word) * 0x9E3779B97F4A7C15L;
                    hash ^= hash >>> 29;
                    upload.put(at, word);
                }
            }
        }
        if (same && hash == content[slot] && filled[slot] == (any ? 1 : 0)) {
            // Nothing that casts a shadow has changed, so the shadow map stays good.
            return;
        }
        content[slot] = hash;
        Pipeline.STATE.units();
        glBindTexture(GL_TEXTURE_3D, voxels.id);
        glTexSubImage3D(GL_TEXTURE_3D, 0, (x & SX - 1) * 16, (y & SY - 1) * 16, (z & SZ - 1) * 16, 16, 16, 16,
                GL_RED_INTEGER, GL_UNSIGNED_INT, upload);
        setSection(x, y, z, any ? 1 : 0);
        revision++;
    }

    private void setSection(int x, int y, int z, int value) {
        int slot = slot(x, y, z);
        if (filled[slot] == value) {
            return;
        }
        filled[slot] = (byte) value;
        flag.put(0, (byte) value);
        Pipeline.STATE.units();
        glBindTexture(GL_TEXTURE_3D, sections.id);
        glTexSubImage3D(GL_TEXTURE_3D, 0, x & SX - 1, y & SY - 1, z & SZ - 1, 1, 1, 1, GL_RED_INTEGER, GL_UNSIGNED_BYTE, flag);
        revision++;
    }

    private int word(BlockState state) {
        if (state.isAir()) {
            return 0;
        }
        int record = records.getInt(state);
        if (record < 0) {
            record = describe(state);
            records.put(state, record);
        }
        int word = record;
        FluidState fluid = state.getFluidState();
        if (!fluid.isEmpty()) {
            word |= fluid.getAmount() << WORD_FLUID_SHIFT;
            if (fluid.is(FluidTags.WATER)) {
                word |= WORD_WATER;
            }
        }
        if (state.getBlock() instanceof FlowerPotBlock) {
            word |= WORD_POTTED;
        }
        return word;
    }

    /** Works out how a block casts shadows and writes it as a new record. Returns 0 for blocks without a shape. */
    private int describe(BlockState state) {
        if (recordCount >= MAX_RECORDS || state.getRenderShape() == RenderShape.INVISIBLE) {
            return 0;
        }
        int id = BlockIds.of(state);
        List<AABB> boxes = new ArrayList<>();
        boolean full = false;
        try {
            boxes.addAll(state.getShape(EmptyBlockGetter.INSTANCE, BlockPos.ZERO).toAabbs());
            full = state.isCollisionShapeFullBlock(EmptyBlockGetter.INSTANCE, BlockPos.ZERO);
        } catch (RuntimeException e) {
            boxes.add(new AABB(0.0, 0.0, 0.0, 1.0, 1.0, 1.0));
        }
        BakedModel model = Minecraft.getInstance().getBlockRenderer().getBlockModel(state);
        List<BakedQuad> quads = BlockIds.quads(model, state, random);
        boolean cross = !quads.isEmpty() && quads.stream().allMatch(VoxelGrid::diagonal);
        boolean plant = BlockIds.isPlant(id);
        boolean leaves = BlockIds.isLeaves(id);
        RenderType layer = ItemBlockRenderTypes.getChunkRenderType(state);
        boolean entityModel = state.getRenderShape() == RenderShape.ENTITYBLOCK_ANIMATED;
        int kind;
        if (cross || plant && !full && id != 10004) {
            kind = KIND_CROSS;
        } else if (boxes.isEmpty()) {
            return 0;
        } else if (layer != RenderType.solid() && (full || leaves || boxes.size() == 1) && !entityModel) {
            kind = KIND_CUTOUT;
        } else if (full && boxes.size() == 1) {
            kind = KIND_CUBE;
        } else {
            kind = KIND_BOXES;
        }
        int flags = (leaves ? FLAG_LEAVES : 0) | (plant ? FLAG_PLANT : 0) | (entityModel ? FLAG_BLOCK_ENTITY : 0)
                | (layer == RenderType.translucent() ? FLAG_TRANSLUCENT : 0)
                | (BlockIds.isFoliage(id) || id == BlockIds.GLASS || id == BlockIds.WEB ? FLAG_NO_GROUND : 0)
                | (id == BlockIds.SAND ? FLAG_SAND : 0) | (state.getLightEmission() >= 2 ? FLAG_GLOWS : 0);
        TextureAtlasSprite sprite = null;
        int tint = -1;
        for (BakedQuad quad : quads) {
            if (sprite == null || quad.getDirection() == Direction.UP) {
                sprite = quad.getSprite();
                tint = quad.isTinted() ? Minecraft.getInstance().getBlockColors().getColor(state, null, null, quad.getTintIndex()) : -1;
            }
        }
        if (sprite == null) {
            sprite = model.getParticleIcon(net.neoforged.neoforge.client.model.data.ModelData.EMPTY);
        }
        int record = recordCount++;
        if (recordCount * RECORD_INTS > recordData.capacity()) {
            IntBuffer larger = MemoryUtil.memCallocInt(recordData.capacity() * 2);
            MemoryUtil.memCopy(MemoryUtil.memAddress(recordData), MemoryUtil.memAddress(larger), recordData.capacity() * 4L);
            MemoryUtil.memFree(recordData);
            recordData = larger;
            uploadedRecords = 0;
        }
        int at = record * RECORD_INTS;
        int boxCount = Math.min(boxes.size(), MAX_BOXES);
        recordData.put(at, kind | boxCount << 4 | flags | (id == 0 ? 0 : id - 9999) << 16);
        recordData.put(at + 1, average(sprite, tint));
        recordData.put(at + 2, unorm(sprite.getU0()) | unorm(sprite.getV0()) << 16);
        recordData.put(at + 3, unorm(sprite.getU1()) | unorm(sprite.getV1()) << 16);
        for (int i = 0; i < boxCount; i++) {
            AABB b = boxes.get(i);
            recordData.put(at + 4 + i, sixteenth(b.minX) | sixteenth(b.minY) << 5 | sixteenth(b.minZ) << 10
                    | sixteenth(b.maxX) << 15 | sixteenth(b.maxY) << 20 | sixteenth(b.maxZ) << 25);
        }
        return record;
    }

    private static boolean diagonal(BakedQuad quad) {
        int[] v = quad.getVertices();
        int stride = v.length / 4;
        float ax = Float.intBitsToFloat(v[stride]) - Float.intBitsToFloat(v[0]);
        float ay = Float.intBitsToFloat(v[stride + 1]) - Float.intBitsToFloat(v[1]);
        float az = Float.intBitsToFloat(v[stride + 2]) - Float.intBitsToFloat(v[2]);
        float bx = Float.intBitsToFloat(v[stride * 2]) - Float.intBitsToFloat(v[0]);
        float by = Float.intBitsToFloat(v[stride * 2 + 1]) - Float.intBitsToFloat(v[1]);
        float bz = Float.intBitsToFloat(v[stride * 2 + 2]) - Float.intBitsToFloat(v[2]);
        float nx = Math.abs(ay * bz - az * by);
        float ny = Math.abs(az * bx - ax * bz);
        float nz = Math.abs(ax * by - ay * bx);
        return ny < 0.01f && nx > 0.05f && Math.abs(nx - nz) < 0.05f * nx;
    }

    private static int average(TextureAtlasSprite sprite, int tint) {
        long r = 0;
        long g = 0;
        long b = 0;
        long n = 0;
        for (int y = 0; y < sprite.contents().height(); y++) {
            for (int x = 0; x < sprite.contents().width(); x++) {
                int abgr = sprite.getPixelRGBA(0, x, y);
                if (abgr >>> 24 > 25) {
                    r += abgr & 255;
                    g += abgr >> 8 & 255;
                    b += abgr >> 16 & 255;
                    n++;
                }
            }
        }
        if (n == 0) {
            return 0;
        }
        int tr = tint == -1 ? 255 : tint >> 16 & 255;
        int tg = tint == -1 ? 255 : tint >> 8 & 255;
        int tb = tint == -1 ? 255 : tint & 255;
        return (int) (r / n * tr / 255) | (int) (g / n * tg / 255) << 8 | (int) (b / n * tb / 255) << 16;
    }

    private static int unorm(float value) {
        return Math.max(0, Math.min(65535, Math.round(value * 65535.0f)));
    }

    private static int sixteenth(double value) {
        return (int) Math.max(0, Math.min(16, Math.round(value * 16.0)));
    }

    private void uploadRecords() {
        if (recordTexture != null) {
            if (uploadedRecords < recordCount) {
                // Whole rows, the buffer is always a multiple of one.
                int from = uploadedRecords / RECORDS_PER_ROW;
                int to = (recordCount + RECORDS_PER_ROW - 1) / RECORDS_PER_ROW;
                Pipeline.STATE.units();
                glBindTexture(GL_TEXTURE_2D, recordTexture.id);
                recordData.position(from * RECORDS_PER_ROW * RECORD_INTS).limit(to * RECORDS_PER_ROW * RECORD_INTS);
                glTexSubImage2D(GL_TEXTURE_2D, 0, 0, from, recordTexture.width, to - from, GL_RGBA_INTEGER, GL_UNSIGNED_INT, recordData);
                recordData.clear();
                uploadedRecords = recordCount;
            }
            return;
        }
        if (buffer == 0) {
            buffer = glGenBuffers();
            uploadedRecords = 0;
        }
        glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
        if (uploadedRecords == 0) {
            glBufferData(GL_SHADER_STORAGE_BUFFER, recordData, GL_DYNAMIC_DRAW);
        } else if (uploadedRecords < recordCount) {
            recordData.position(uploadedRecords * RECORD_INTS).limit(recordCount * RECORD_INTS);
            glBufferSubData(GL_SHADER_STORAGE_BUFFER, uploadedRecords * RECORD_INTS * 4L, recordData);
            recordData.clear();
        }
        uploadedRecords = recordCount;
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER, RECORD_BINDING, buffer);
        // Like with uniform buffers, everyone binds before use.
        glBindBuffer(GL_SHADER_STORAGE_BUFFER, 0);
    }

    public void delete() {
        voxels.delete();
        sections.delete();
        if (recordTexture != null) {
            recordTexture.delete();
        }
        MemoryUtil.memFree(upload);
        MemoryUtil.memFree(flag);
        MemoryUtil.memFree(recordData);
        if (buffer != 0) {
            glDeleteBuffers(buffer);
        }
    }
}
