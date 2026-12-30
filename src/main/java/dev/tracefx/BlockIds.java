package dev.tracefx;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL12C.*;
import static org.lwjgl.opengl.GL30C.*;

import dev.tracefx.gl.Tex;
import it.unimi.dsi.fastutil.objects.Reference2IntOpenHashMap;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import net.minecraft.Util;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.block.BlockModelShaper;
import net.minecraft.client.renderer.block.model.BakedQuad;
import net.minecraft.client.renderer.texture.TextureAtlas;
import net.minecraft.client.renderer.texture.TextureAtlasSprite;
import net.minecraft.client.resources.model.BakedModel;
import net.minecraft.core.Direction;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.core.registries.Registries;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.tags.TagKey;
import net.minecraft.util.RandomSource;
import net.minecraft.world.item.Item;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.FlowerPotBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.block.state.properties.Property;
import org.lwjgl.system.MemoryUtil;

/**
 * Trace's block numbers. The chunk vertices of the game carry no block, so the numbers go into a small texture laid out
 * like the block atlas: the shaders look up which block the texture under a vertex belongs to.
 */
public final class BlockIds {
    public static final int WATER = 10010;
    public static final int GLASS = 10020;
    public static final int WEB = 10027;
    public static final int LAVA = 10035;
    public static final int SAND = 10060;
    /** Atlas pixels per texel of the lookup texture. */
    private static final int CELL = 4;

    private record Vote(int id, int emission, boolean owner, boolean solid) {
    }

    private static final class SpriteInfo {
        int ownerId = -1;
        int otherId = -1;
        int ownerEmission = 15;
        int otherEmission = 15;
        boolean owned;
        boolean seen;
        boolean solid;

        void add(Vote vote) {
            if (vote.owner) {
                ownerId = owned ? merge(ownerId, vote.id) : vote.id;
                ownerEmission = Math.min(ownerEmission, vote.emission);
                owned = true;
            } else {
                solid |= vote.solid;
                otherId = seen ? merge(otherId, vote.id) : vote.id;
                otherEmission = Math.min(otherEmission, vote.emission);
                seen = true;
            }
        }

        /** Blocks that share a texture must agree, except that plants win over blocks Trace does not know. */
        private static int merge(int a, int b) {
            if (a == b) {
                return a;
            }
            if (a == 0 || b == 0) {
                int known = Math.max(a, b);
                return isFoliage(known) ? known : 0;
            }
            return a;
        }

        int id() {
            // A full block without a number that borrows the texture of a plant would sway along.
            return owned ? ownerId : solid && isFoliage(otherId) ? 0 : Math.max(otherId, 0);
        }

        int emission() {
            return owned ? ownerEmission : seen ? otherEmission : 0;
        }
    }

    private static volatile Reference2IntOpenHashMap<BlockState> ids = new Reference2IntOpenHashMap<>();
    private static Map<Item, Integer> itemIds = Map.of();
    private static CompletableFuture<ByteBuffer> pending;
    private static boolean dirty = true;
    private static int width;
    private static int height;
    private static int version;
    private static Tex texture;

    private BlockIds() {
    }

    public static boolean isLeaves(int id) {
        return id == 10000 || id == 10011 || id == 10017;
    }

    public static boolean isPlant(int id) {
        return id >= 10001 && id <= 10009 || id >= 10012 && id <= 10016 || id == 10018;
    }

    public static boolean isFoliage(int id) {
        return isLeaves(id) || isPlant(id);
    }

    public static int of(BlockState state) {
        return ids.getInt(state);
    }

    public static int item(Item item) {
        return itemIds.getOrDefault(item, 0);
    }

    /** Models, textures or tags changed. */
    public static void markDirty() {
        dirty = true;
    }

    public static Tex texture() {
        return texture;
    }

    /** Runs once per frame on the render thread. Returns true when new numbers came into use. */
    public static boolean tick() {
        if (dirty && pending == null) {
            dirty = false;
            ids = parseBlocks();
            itemIds = parseItems();
            TextureAtlas atlas = (TextureAtlas) Minecraft.getInstance().getTextureManager().getTexture(TextureAtlas.LOCATION_BLOCKS);
            TextureAtlasSprite any = atlas.getSprite(ResourceLocation.withDefaultNamespace("block/stone"));
            // A sprite knows its pixel position and its share of the atlas, which gives the atlas size.
            width = Math.round(any.contents().width() / (any.getU1() - any.getU0()));
            height = Math.round(any.contents().height() / (any.getV1() - any.getV0()));
            int w = width;
            int h = height;
            Reference2IntOpenHashMap<BlockState> current = ids;
            BlockModelShaper models = Minecraft.getInstance().getBlockRenderer().getBlockModelShaper();
            pending = CompletableFuture.supplyAsync(() -> build(current, models, atlas, w, h), Util.backgroundExecutor());
        }
        if (pending == null || !pending.isDone()) {
            return false;
        }
        CompletableFuture<ByteBuffer> done = pending;
        pending = null;
        try {
            ByteBuffer data = done.join();
            if (texture != null) {
                texture.delete();
            }
            int previous = glGetInteger(GL_TEXTURE_BINDING_2D);
            int alignment = glGetInteger(GL_UNPACK_ALIGNMENT);
            int row = glGetInteger(GL_UNPACK_ROW_LENGTH);
            int skipRows = glGetInteger(GL_UNPACK_SKIP_ROWS);
            int skipPixels = glGetInteger(GL_UNPACK_SKIP_PIXELS);
            glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
            glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
            glPixelStorei(GL_UNPACK_SKIP_ROWS, 0);
            glPixelStorei(GL_UNPACK_SKIP_PIXELS, 0);
            texture = Tex.create(GL_TEXTURE_2D, GL_RGBA16UI, cells(width), cells(height), 1, false, true, data);
            glPixelStorei(GL_UNPACK_ALIGNMENT, alignment);
            glPixelStorei(GL_UNPACK_ROW_LENGTH, row);
            glPixelStorei(GL_UNPACK_SKIP_ROWS, skipRows);
            glPixelStorei(GL_UNPACK_SKIP_PIXELS, skipPixels);
            glBindTexture(GL_TEXTURE_2D, previous);
            MemoryUtil.memFree(data);
            version++;
            return true;
        } catch (RuntimeException e) {
            TraceFX.LOG.error("Could not build the block lookup texture", e);
            return false;
        }
    }

    public static int version() {
        return version;
    }

    private static int cells(int pixels) {
        return Math.max(1, pixels / CELL);
    }

    private static ByteBuffer build(Reference2IntOpenHashMap<BlockState> ids, BlockModelShaper models, TextureAtlas atlas,
                                    int width, int height) {
        Map<TextureAtlasSprite, SpriteInfo> sprites = new IdentityHashMap<>();
        RandomSource random = RandomSource.create(42L);
        for (Block block : BuiltInRegistries.BLOCK) {
            if (block instanceof FlowerPotBlock) {
                continue;
            }
            ResourceLocation key = BuiltInRegistries.BLOCK.getKey(block);
            Map<BakedModel, int[]> seen = new IdentityHashMap<>();
            for (BlockState state : block.getStateDefinition().getPossibleStates()) {
                int id = ids.getInt(state);
                int emission = Math.min(state.getLightEmission(), 15);
                BakedModel model = models.getBlockModel(state);
                int[] before = seen.put(model, new int[] {id, emission});
                if (before != null && before[0] == id && before[1] == emission) {
                    continue;
                }
                for (TextureAtlasSprite sprite : sprites(model, state, random)) {
                    ResourceLocation name = sprite.contents().name();
                    String path = name.getPath().substring(name.getPath().lastIndexOf('/') + 1);
                    boolean owner = name.getNamespace().equals(key.getNamespace()) && path.startsWith(key.getPath());
                    sprites.computeIfAbsent(sprite, s -> new SpriteInfo()).add(new Vote(id, emission, owner, id == 0 && state.canOcclude()));
                }
            }
        }
        int w = cells(width);
        int h = cells(height);
        ByteBuffer out = MemoryUtil.memCalloc(w * h * 8);
        sprites.forEach((sprite, info) -> write(out, w, h, sprite, info.id(), info.emission()));
        for (String name : List.of("block/water_still", "block/water_flow", "block/water_overlay")) {
            write(out, w, h, atlas.getSprite(ResourceLocation.withDefaultNamespace(name)), WATER, 0);
        }
        for (String name : List.of("block/lava_still", "block/lava_flow")) {
            write(out, w, h, atlas.getSprite(ResourceLocation.withDefaultNamespace(name)), LAVA, 15);
        }
        return out;
    }

    private static void write(ByteBuffer out, int w, int h, TextureAtlasSprite sprite, int id, int emission) {
        int spriteWidth = sprite.contents().width();
        int spriteHeight = sprite.contents().height();
        int x0 = sprite.getX() / CELL;
        int y0 = sprite.getY() / CELL;
        int x1 = Math.min(w, (sprite.getX() + spriteWidth + CELL - 1) / CELL);
        int y1 = Math.min(h, (sprite.getY() + spriteHeight + CELL - 1) / CELL);
        for (int y = y0; y < y1; y++) {
            for (int x = x0; x < x1; x++) {
                int at = (y * w + x) * 8;
                out.putShort(at, (short) ((id == 0 ? 0 : id - 9999) | emission << 8));
                out.putShort(at + 2, (short) sprite.getX());
                out.putShort(at + 4, (short) sprite.getY());
                out.putShort(at + 6, (short) (cellCount(spriteWidth) | cellCount(spriteHeight) << 8));
            }
        }
    }

    private static int cellCount(int pixels) {
        return Math.max(1, Math.min(255, pixels / CELL));
    }

    static List<TextureAtlasSprite> sprites(BakedModel model, BlockState state, RandomSource random) {
        List<TextureAtlasSprite> out = new ArrayList<>();
        for (BakedQuad quad : quads(model, state, random)) {
            if (!out.contains(quad.getSprite())) {
                out.add(quad.getSprite());
            }
        }
        return out;
    }

    static List<BakedQuad> quads(BakedModel model, BlockState state, RandomSource random) {
        List<BakedQuad> out = new ArrayList<>();
        try {
            random.setSeed(42L);
            out.addAll(model.getQuads(state, null, random));
            for (Direction side : Direction.values()) {
                random.setSeed(42L);
                out.addAll(model.getQuads(state, side, random));
            }
        } catch (RuntimeException | LinkageError e) {
            // Some modded models need data from the world. They keep the default block number.
        }
        return out;
    }

    private static Map<Integer, List<String>> parse(String file, String prefix) {
        Map<Integer, List<String>> out = new java.util.LinkedHashMap<>();
        for (String line : ShaderSource.read(file).replaceAll("\\\\\\s*\n", " ").split("\n")) {
            int split = line.indexOf('=');
            if (line.startsWith(prefix) && split > 0) {
                out.put(Integer.parseInt(line.substring(prefix.length(), split).trim()),
                        List.of(line.substring(split + 1).trim().split("\\s+")));
            }
        }
        return out;
    }

    private static Reference2IntOpenHashMap<BlockState> parseBlocks() {
        Reference2IntOpenHashMap<BlockState> out = new Reference2IntOpenHashMap<>();
        Map<Integer, List<String>> entries = parse("/block.properties", "block.");
        entries.forEach((id, names) -> names.stream().filter(name -> !name.startsWith("%")).forEach(name -> {
            // "minecraft:tall_grass:half=lower", with the namespace and the properties optional.
            List<String> parts = new ArrayList<>(List.of(name.split(":")));
            List<String> properties = new ArrayList<>();
            while (parts.get(parts.size() - 1).contains("=")) {
                properties.add(parts.remove(parts.size() - 1));
            }
            ResourceLocation key = parts.size() > 1 ? ResourceLocation.fromNamespaceAndPath(parts.get(0), parts.get(1))
                    : ResourceLocation.withDefaultNamespace(parts.get(0));
            BuiltInRegistries.BLOCK.getOptional(key).ifPresent(block -> {
                for (BlockState state : block.getStateDefinition().getPossibleStates()) {
                    if (properties.stream().allMatch(p -> matches(state, p))) {
                        out.putIfAbsent(state, id.intValue());
                    }
                }
            });
        }));
        entries.forEach((id, names) -> names.stream().filter(name -> name.startsWith("%")).forEach(name -> {
            TagKey<Block> tag = TagKey.create(Registries.BLOCK, ResourceLocation.parse(name.substring(1)));
            BuiltInRegistries.BLOCK.getTag(tag).ifPresent(holders -> holders.forEach(holder -> {
                for (BlockState state : holder.value().getStateDefinition().getPossibleStates()) {
                    out.putIfAbsent(state, id.intValue());
                }
            }));
        }));
        return out;
    }

    private static boolean matches(BlockState state, String property) {
        String[] pair = property.split("=");
        Property<?> found = state.getBlock().getStateDefinition().getProperty(pair[0]);
        return found != null && valueName(state, found).equals(pair[1]);
    }

    private static <T extends Comparable<T>> String valueName(BlockState state, Property<T> property) {
        return property.getName(state.getValue(property));
    }

    private static Map<Item, Integer> parseItems() {
        Map<Item, Integer> out = new HashMap<>();
        parse("/item.properties", "item.").forEach((id, names) -> names.forEach(name ->
                BuiltInRegistries.ITEM.getOptional(ResourceLocation.parse(name)).ifPresent(item -> out.put(item, id))));
        return out;
    }
}
