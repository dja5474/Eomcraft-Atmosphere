package dev.tracefx;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL12C.*;
import static org.lwjgl.opengl.GL13C.*;
import static org.lwjgl.opengl.GL20C.glDrawBuffers;
import static org.lwjgl.opengl.GL30C.*;
import static org.lwjgl.opengl.GL33C.glBindSampler;
import static org.lwjgl.opengl.GL42C.*;
import static org.lwjgl.opengl.GL44C.glBindImageTextures;
import static org.lwjgl.opengl.GL44C.glBindSamplers;
import static org.lwjgl.opengl.GL44C.glBindTextures;

import com.mojang.blaze3d.pipeline.RenderTarget;
import com.mojang.blaze3d.platform.GlStateManager;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.vertex.BufferBuilder;
import com.mojang.blaze3d.vertex.BufferUploader;
import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.Tesselator;
import com.mojang.blaze3d.vertex.VertexBuffer;
import com.mojang.blaze3d.vertex.VertexFormat;
import dev.tracefx.gl.GlState;
import dev.tracefx.gl.Prog;
import dev.tracefx.gl.Tex;
import dev.tracefx.mixin.LevelRendererAccess;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import net.minecraft.ChatFormatting;
import net.minecraft.client.Camera;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.GameRenderer;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.ShaderInstance;
import net.minecraft.network.chat.Component;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.world.effect.MobEffects;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.material.FogType;
import net.minecraft.world.phys.Vec3;
import org.joml.Matrix4f;
import org.lwjgl.opengl.GL;
import org.lwjgl.system.MemoryUtil;

/**
 * Runs Trace around the game's own frame: the world is drawn into HDR buffers with {@link TraceShaders}, then the
 * composite passes run in the order of the shader pack and the result goes back into the game's framebuffer.
 */
public final class Pipeline {
    static final GlState STATE = new GlState();
    private static final float NO_FOG = 1.0e7f;
    private static final ResourceLocation SUN = new ResourceLocation("textures/environment/sun.png");
    private static final ResourceLocation MOON = new ResourceLocation("textures/environment/moon_phases.png");

    /** The item being drawn when it is one that glows, else 0. */
    public static int currentItem;
    /** Which part of the sky is being drawn, by Iris' numbers. */
    public static int skyStage;

    private static Pipeline instance;
    private static Phase phase = Phase.NONE;
    private static boolean failed;
    private static int boundFbo;
    private static int outputs;
    private static Matrix4f cleanProjection;
    private static Prog copyDepth;
    /** What is on our texture units, counted from {@link Units#FIRST}. */
    private static final int[] BOUND = new int[Units.TEXTURES.size()];

    private final Map<String, String> options = Options.pipelineSnapshot();
    private final boolean end;
    private final boolean volumetric = Options.on("ATMOSPHERE_VOLUMETRIC");
    private final boolean froxels = volumetric && Options.on("AIR_FROXELS");
    private final int antialiasing = Options.integer("ANTIALIASING");
    private final int waterStyle = Options.integer("WATER_STYLE");
    private final Map<String, Prog> programs = new HashMap<>();
    private final Map<String, Tex> textures = new HashMap<>();
    private final Map<String, Tex> spare = new HashMap<>();
    private final List<Tex> staticTextures = new ArrayList<>();
    private final VoxelGrid grid = new VoxelGrid();
    /** A framebuffer for each set of textures that is drawn into. Drivers check one anew when its textures change. */
    private final Map<List<Integer>, Integer> framebuffers = new HashMap<>();
    private final int vao = glGenVertexArrays();
    private TraceShaders shaders;
    private ShadowMap shadows;
    private int width;
    private int height;
    private RenderTarget target;
    private boolean captured;
    private boolean translucentPending;
    private boolean skyCopied;
    /** The game's own rain and snow were drawn into their own texture this frame. */
    private boolean weatherDrawn;
    private boolean weatherOpen;
    private int groundRevision = -1;
    private Vec3 groundCamera = Vec3.ZERO;

    // ---------------------------------------------------------------- entry points

    public static Phase phase() {
        return phase;
    }

    public static void setPhase(Phase next) {
        phase = next;
    }

    /** True from the start to the end of drawing the world with the shaders on. */
    public static boolean drawing() {
        return phase != Phase.NONE;
    }

    /** True when the shaders are on in this world, also outside of drawing. Chunk building asks for this. */
    public static boolean active() {
        return Options.enabled() && !failed && !IrisCompat.packInUse() && TraceFX.problem() == null;
    }

    public static void sectionChanged(int x, int y, int z) {
        if (instance != null) {
            instance.grid.markDirty(x, y, z);
        }
    }

    /** An item is about to be drawn. The ones that glow are drawn on their own, with their number set. */
    public static void beginItem(ItemStack stack, MultiBufferSource buffers) {
        if (drawing() && phase != Phase.SHADOW && buffers instanceof MultiBufferSource.BufferSource source) {
            int id = BlockIds.item(stack.getItem());
            if (id != 0) {
                source.endBatch();
                currentItem = id;
            }
        }
    }

    public static void endItem(MultiBufferSource buffers) {
        if (currentItem != 0 && buffers instanceof MultiBufferSource.BufferSource source) {
            source.endBatch();
            currentItem = 0;
        }
    }

    /** Lets a failed setup try again, after the options changed. */
    public static void retry() {
        failed = false;
    }

    /** Before the game draws the world into its main framebuffer. */
    public static void begin() {
        phase = Phase.NONE;
        cleanProjection = null;
        Minecraft mc = Minecraft.getInstance();
        if (IrisCompat.update() && IrisCompat.packInUse()) {
            // Iris builds the chunks anew by itself when its shader pack changes.
            free();
        }
        if (!active() || mc.level == null || mc.gameRenderer.isPanoramicMode()) {
            return;
        }
        boolean end = mc.level.dimension() == Level.END;
        try {
            if (instance == null || instance.end != end || !instance.options.equals(Options.pipelineSnapshot())) {
                free();
                STATE.save();
                STATE.units();
                try {
                    instance = new Pipeline(end);
                    instance.load();
                } finally {
                    STATE.restore();
                }
            }
            instance.beginFrame(mc);
            phase = Phase.SKY;
        } catch (RuntimeException e) {
            fail(e);
        }
    }

    private static void fail(RuntimeException e) {
        TraceFX.LOG.error("The shaders could not be used, the game keeps its normal look", e);
        failed = true;
        phase = Phase.NONE;
        if (instance != null) {
            instance.release();
        }
        free();
        Minecraft mc = Minecraft.getInstance();
        mc.gui.getChat().addMessage(Component.translatable("eomcraft_atmosphere.failed").withStyle(ChatFormatting.RED));
        // The chunks were built for the shaders.
        mc.levelRenderer.allChanged();
    }

    public static void free() {
        if (instance != null) {
            instance.delete();
            instance = null;
        }
    }

    /** The first projection the game asks for in a frame is the one without view bobbing. */
    public static void projection(Matrix4f projection) {
        if (drawing() && cleanProjection == null) {
            cleanProjection = new Matrix4f(projection);
        }
    }

    public static void beginLevel(Camera camera, float partial, Matrix4f view, Matrix4f projection) {
        if (drawing()) {
            try {
                instance.prepare(camera, partial, view, projection);
            } catch (RuntimeException e) {
                fail(e);
            }
        }
    }

    /** Draws the sky in place of the game's. Returns false when the game should draw its own. */
    public static boolean drawSky(Camera camera, float partial, Matrix4f view, Matrix4f projection) {
        if (!drawing() || !FrameState.overworldSky) {
            return false;
        }
        FogType fluid = camera.getFluidInCamera();
        boolean blind = camera.getEntity() instanceof LivingEntity living
                && (living.hasEffect(MobEffects.BLINDNESS) || living.hasEffect(MobEffects.DARKNESS));
        if (fluid != FogType.LAVA && fluid != FogType.POWDER_SNOW && !blind) {
            instance.sky(partial, view, projection);
        }
        return true;
    }

    /** The game has set up the distance fog. Trace draws its own, so the game's shaders get none. */
    public static void fog(Camera camera, float partial) {
        if (drawing()) {
            FrameState.fog(camera, partial, RenderSystem.getShaderFogStart(), RenderSystem.getShaderFogEnd(), RenderSystem.getShaderFogColor());
            FrameUniforms.upload();
            RenderSystem.setShaderFogStart(NO_FOG);
            RenderSystem.setShaderFogEnd(NO_FOG * 1.1f);
        }
    }

    /** Solid things are done, the next chunk layer is the translucent one. */
    public static void solidDone() {
        if (drawing()) {
            // Only the colors, the rest of the lava stays as it is.
            outputs(1);
            Measure.mark("lava");
            Effects.solidDone(true);
            Measure.mark("world");
            phase = Phase.TRANSLUCENT;
            instance.translucentPending = true;
        }
    }

    /**
     * The game draws rain and snow. The clouds only come in the composite passes and would cover them, so they go into a
     * texture that is laid over the finished picture.
     */
    public static void weather(boolean start) {
        if (!drawing() || boundFbo != instance.target.frameBufferId || start == instance.weatherOpen) {
            return;
        }
        instance.weatherOpen = start;
        Tex tex = instance.textures.get(start ? "weather" : "colortex0");
        glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex.id, 0);
        if (start) {
            outputs(1);
            if (!instance.weatherDrawn) {
                instance.weatherDrawn = true;
                glClearBufferfv(GL_COLOR, 0, new float[4]);
            }
            RenderSystem.blendFuncSeparate(GlStateManager.SourceFactor.SRC_ALPHA, GlStateManager.DestFactor.ONE_MINUS_SRC_ALPHA,
                    GlStateManager.SourceFactor.ONE, GlStateManager.DestFactor.ONE_MINUS_SRC_ALPHA);
        } else {
            RenderSystem.defaultBlendFunc();
        }
    }

    public static void endLevel() {
        if (drawing()) {
            Measure.mark("depth");
            STATE.save();
            instance.beforeTranslucent();
            instance.copyMainDepth("depthtex0");
            STATE.restore();
            Measure.mark("hand");
            phase = Phase.HAND;
        }
    }

    /** After the hand: the composite passes, then back to the game. */
    public static void finish() {
        if (!drawing()) {
            return;
        }
        phase = Phase.NONE;
        try {
            STATE.save();
            Effects.inside = true;
            try {
                instance.composite();
            } finally {
                Effects.inside = false;
                STATE.restore();
                instance.release();
                Measure.mark("gui");
            }
        } catch (RuntimeException e) {
            fail(e);
        }
    }

    public static ShaderInstance replace(ShaderInstance original) {
        return drawing() && original != null ? instance.shaders.replace(original, phase) : null;
    }

    public static void onBindFramebuffer(int target, int id) {
        if (target != GL_READ_FRAMEBUFFER) {
            boundFbo = id;
        }
    }

    /** Opens as many of the world buffers as the next draw writes. The masks are never blended. */
    public static void outputs(int count) {
        if (!drawing() || phase == Phase.SHADOW || boundFbo != instance.target.frameBufferId) {
            return;
        }
        if (count != outputs) {
            outputs = count;
            drawBuffers(count);
        }
        for (int i = 1; i < count; i++) {
            glDisablei(GL_BLEND, i);
        }
    }

    private static void drawBuffers(int count) {
        int[] buffers = new int[count];
        for (int i = 0; i < count; i++) {
            buffers[i] = GL_COLOR_ATTACHMENT0 + i;
        }
        glDrawBuffers(buffers);
    }

    /** A chunk layer starts. Sodium does not go through the game's shaders, so its buffers are opened here. */
    public static void chunkLayer(boolean translucent, boolean start) {
        if (!drawing() || phase == Phase.SHADOW) {
            return;
        }
        if (start && !translucent && TraceFX.CHUNK_FADE && !instance.skyCopied) {
            instance.skyCopied = true;
            STATE.save();
            instance.copySky();
            STATE.restore();
        }
        if (start && translucent && instance.translucentPending) {
            Measure.mark("depth");
            STATE.save();
            instance.beforeTranslucent();
            STATE.restore();
            Measure.mark("translucent");
        }
        if (TraceFX.SODIUM) {
            outputs(start ? translucent ? 4 : 2 : 1);
        }
    }

    // ---------------------------------------------------------------- setup

    private Pipeline(boolean end) {
        this.end = end;
    }

    /** Development only: writes the bytes of a texture into a file. */
    static void dumpTexture(String name, java.nio.file.Path file) {
        Tex tex = instance == null ? null : name.equals("tfxVoxels") ? instance.grid.voxels() : instance.textures.get(name);
        if (tex == null) {
            return;
        }
        boolean whole = tex.format == GL_R32UI;
        ByteBuffer pixels = MemoryUtil.memAlloc(tex.width * tex.height * (tex.target == GL_TEXTURE_3D ? 128 * 256 / tex.height : 1) * 4);
        STATE.save();
        STATE.units();
        glBindTexture(tex.target, tex.id);
        glGetTexImage(tex.target, 0, whole ? org.lwjgl.opengl.GL30C.GL_RED_INTEGER : GL_RGBA, whole ? GL_UNSIGNED_INT : GL_UNSIGNED_BYTE, pixels);
        STATE.restore();
        byte[] bytes = new byte[pixels.remaining()];
        pixels.get(bytes);
        MemoryUtil.memFree(pixels);
        try {
            java.nio.file.Files.write(file, bytes);
            TraceFX.LOG.info("texture {} {}x{} camera {}", name, tex.width, tex.height, Minecraft.getInstance().gameRenderer.getMainCamera().getBlockPosition());
        } catch (IOException e) {
            TraceFX.LOG.error("Could not write {}", file, e);
        }
    }

    /** Development only: compiles everything without drawing. */
    static void compileCheck(boolean end) {
        Pipeline pipeline = new Pipeline(end);
        STATE.save();
        STATE.units();
        try {
            pipeline.load();
        } catch (RuntimeException e) {
            TraceFX.LOG.error("compile check", e);
        } finally {
            pipeline.delete();
            STATE.restore();
        }
    }

    private void load() {
        long start = System.nanoTime();
        shaders = new TraceShaders(end);
        boolean shadowsOn = Options.on("SHADOWS");
        boolean shafts = Options.on("WORLD_SHAFTS") && shadowsOn && (Options.integer("WORLD_SHAFT_MODE") == 1 || !volumetric);
        if (shadowsOn) {
            shadows = new ShadowMap(end);
        }
        draw("hand_depth", "/tracefx/hand_depth.fsh.glsl", "/tracefx/full.vsh.glsl");
        draw("sky", "/program/gbuffers/sky.fsh.glsl", "/tracefx/sky.vsh.glsl");
        if (shadowsOn && waterStyle != 0 || shadowsOn && Options.on("BIOME_MOTES")
                || shadowsOn && Options.on("DESERT_DUST")) {
            compute("ground_map", "/tracefx/ground_map.csh.glsl");
        }
        compute("shore_map");
        if (shadowsOn && waterStyle != 0 && (waterStyle != 1 || Options.on("WATER_WAKES"))) {
            compute("shore_water");
        }
        if (shadowsOn && waterStyle > 1) {
            compute("shore_land");
        }
        draw("water");
        if (Options.on("BLOOM")) {
            draw("bloom_bright");
            draw("bloom_combine");
        }
        if (!end) {
            if (froxels) {
                compute("air_froxels");
            } else if (volumetric) {
                draw("air");
            }
            compute("cloud_mask");
            compute("cloud_mask_near");
            if (shafts) {
                compute("world_shafts");
            }
        }
        draw("edges");
        if ((Options.on("WEATHER_SANDSTORM") || Options.on("BIOME_MOTES") || Options.on("ATMOSPHERE_CAVE_DUST"))
                && (froxels || !volumetric)) {
            compute("storm");
            compute("storm_grains");
        }
        if (!end && Options.integer("CLOUD_STYLE") > 0) {
            compute("clouds");
        }
        if (!end && (froxels || !volumetric)
                && (Options.on("DESERT_DUST") || Options.on("WEATHER_SANDSTORM") || Options.on("WEATHER_BLIZZARD"))) {
            compute("weather_fx");
        }
        draw("scene");
        if (antialiasing > 0) {
            String kind = antialiasing == 2 ? "cmaa_" : "smaa_";
            draw("aa1", "/program/composite/" + kind + "edges.fsh.glsl", "/tracefx/aa.vsh.glsl");
            draw("aa2", "/program/composite/" + kind + (antialiasing == 2 ? "shapes" : "weights") + ".fsh.glsl", "/tracefx/aa.vsh.glsl");
            draw("aa3", "/program/composite/" + kind + "blend.fsh.glsl", "/tracefx/aa.vsh.glsl");
        }
        draw("final", "/program/final.fsh.glsl", "/tracefx/full.vsh.glsl");
        TraceFX.failCollected();
        loadTextures();
        fixedTargets();
        FrameState.reset();
        TraceFX.LOG.info("Shaders ready after {} ms", (System.nanoTime() - start) / 1_000_000L);
    }

    private void draw(String name) {
        draw(name, "/program/composite/" + name + ".fsh.glsl", "/tracefx/full.vsh.glsl");
    }

    private void draw(String name, String fragment, String vertex) {
        String stage = "uniform int renderStage;\n";
        programs.put(name, Prog.draw(name, ShaderSource.program(vertex, end, ""), ShaderSource.program(fragment, end, stage)));
    }

    private void compute(String name) {
        compute(name, "/program/composite/" + name + ".csh.glsl");
    }

    private void compute(String name, String path) {
        if (TraceFX.PLAIN) {
            return;
        }
        programs.put(name, Prog.compute(name, ShaderSource.program(path, end, "")));
    }

    private void loadTextures() {
        for (String[] entry : new String[][] {
            {"waterNoiseTexture", "water-normal", "linear", "repeat"}, {"atmosphereRamps", "atmosphere_ramps", "linear", "clamp"},
            {"moodRamps", "mood_ramps", "linear", "clamp"}, {"dustDrift", "dust_drift", "nearest", "repeat"},
            {"motesSheet", "motes_sheet", "nearest", "repeat"}, {"windStreaks", "wind_streaks", "nearest", "repeat"},
            {"cloudMap", "cloud_map", "nearest", "repeat"}, {"cloudDissolve", "cloud_dissolve", "nearest", "repeat"},
            {"animeCloudLayout", "anime_cloud_layout", "nearest", "repeat"}, {"waterPixel", "water_pixel", "nearest", "repeat"},
            {"nightSky", "night_sky", "nearest", "repeat"}, {"endNebula", "end_nebula", "nearest", "repeat"},
            {"smaaAreaTex", "smaaArea", "linear", "clamp"}, {"smaaSearchTex", "smaaSearch", "linear", "clamp"}}) {
            put(entry[0], image("/textures/" + entry[1] + ".png", entry[2].equals("linear"), entry[3].equals("clamp")));
        }
        put("animeCloudVolume", volume("/textures/anime_cloud_volume.dat", 96, 48, 768));
        put("dustPuffVolume", volume("/textures/dust_puff_volume.dat", 32, 32, 288));
    }

    private void put(String name, Tex tex) {
        staticTextures.add(tex);
        textures.put(name, tex);
    }

    private static Tex image(String path, boolean linear, boolean clamp) {
        try (NativeImage image = NativeImage.read(new ByteArrayInputStream(ShaderSource.bytes(path)))) {
            int w = image.getWidth();
            int h = image.getHeight();
            ByteBuffer pixels = MemoryUtil.memAlloc(w * h * 4);
            for (int y = 0; y < h; y++) {
                for (int x = 0; x < w; x++) {
                    pixels.putInt((y * w + x) * 4, image.getPixelRGBA(x, y));
                }
            }
            Tex tex = Tex.create(GL_TEXTURE_2D, GL_RGBA8, w, h, 1, linear, clamp, pixels);
            MemoryUtil.memFree(pixels);
            return tex;
        } catch (IOException e) {
            throw new IllegalStateException("Could not read " + path, e);
        }
    }

    private static Tex volume(String path, int w, int h, int d) {
        byte[] bytes = ShaderSource.bytes(path);
        if (bytes.length != w * h * d) {
            throw new IllegalStateException(path + " has the wrong size: " + bytes.length);
        }
        ByteBuffer pixels = MemoryUtil.memAlloc(bytes.length).put(bytes).flip();
        Tex tex = Tex.create(GL_TEXTURE_3D, GL_R8, w, h, d, true, true, pixels);
        MemoryUtil.memFree(pixels);
        return tex;
    }

    private void fixedTargets() {
        boolean bloom = Options.on("BLOOM");
        Tex first = Tex.create2D(GL_R11F_G11F_B10F, bloom ? 1024 : 1, bloom ? 512 : 1, true);
        first.enableMips();
        put("colortex1", first);
        Tex second = Tex.create2D(GL_R11F_G11F_B10F, bloom ? 1024 : 1, bloom ? 512 : 1, true);
        second.enableMips();
        staticTextures.add(second);
        spare.put("colortex1", second);
        put("colortex13", cleared(Tex.create2D(GL_RGBA8, waterStyle == 0 ? 1 : 1024, waterStyle == 0 ? 1 : 3200, true)));
        put("groundMapSampler", cleared(Tex.create2D(GL_R32UI, 128, 256, false)));
        boolean small = Options.on("WORLD_SHAFTS") && Options.on("SHADOWS") && Options.integer("WORLD_SHAFT_MODE") == 0;
        put("airFroxelSampler", cleared(!froxels ? Tex.create3D(GL_RGBA16F, 1, 1, 1, true)
                : small ? Tex.create3D(GL_RGBA16F, 192, 108, 44, true) : Tex.create3D(GL_RGBA16F, 160, 90, 64, true)));
    }

    private static Tex cleared(Tex tex) {
        tex.clear();
        return tex;
    }

    private void resize(int w, int h) {
        releaseTargets();
        width = w;
        height = h;
        // Half the memory to move in every pass over the whole screen, as Trace asks for unless told to be precise.
        int color = Options.integer("HDR_PRECISION") == 0 ? GL_R11F_G11F_B10F : GL_RGBA16F;
        for (String name : List.of("colortex0", "colortex2", "colortex12")) {
            int format = name.equals("colortex0") ? color : GL_RGBA8;
            textures.put(name, cleared(Tex.create2D(format, w, h, true)));
            spare.put(name, cleared(Tex.create2D(format, w, h, true)));
        }
        if (TraceFX.CHUNK_FADE) {
            textures.put("tfxSky", Tex.create2D(GL_RGBA16F, w, h, false));
        }
        textures.put("weather", Tex.create2D(GL_RGBA8, w, h, false));
        textures.put("colortex3", Tex.create2D(GL_RGBA8, w, h, true));
        textures.put("colortex14", Tex.create2D(GL_RGBA8, w, h, true));
        textures.put("colortex9", cleared(Tex.create2D(GL_RGBA16F, scale(w, 0.51f), scale(h, 0.51f), true)));
        textures.put("colortex11", cleared(Tex.create2D(programs.containsKey("air") ? GL_RGBA16F : GL_RG16F, w, h, true)));
        textures.put("colortex15", cleared(Tex.create2D(GL_RGBA16F, scale(w, 0.52f), scale(h, 0.26f), true)));
        boolean fullShafts = Options.integer("WORLD_SHAFT_MODE") == 1 || !volumetric;
        textures.put("shaftHistorySampler", cleared(fullShafts ? Tex.create2D(GL_RGBA16F, w, scale(h, 0.5f), true)
                : Tex.create2D(GL_RGBA16F, 384, 108, true)));
        for (String name : List.of("depthtex0", "depthtex1")) {
            textures.put(name, Tex.create2D(GL_R32F, w, h, false));
        }
    }

    private static int scale(int size, float share) {
        return Math.max(1, (int) Math.ceil(size * share));
    }

    private static final List<String> SCREEN_SIZED = List.of("colortex0", "colortex2", "colortex12", "colortex3", "colortex14",
            "colortex9", "colortex11", "colortex15", "shaftHistorySampler", "depthtex0", "depthtex1", "weather", "tfxSky");

    private void releaseTargets() {
        framebuffers.values().forEach(org.lwjgl.opengl.GL30C::glDeleteFramebuffers);
        framebuffers.clear();
        for (String name : SCREEN_SIZED) {
            Tex tex = textures.remove(name);
            if (tex != null) {
                tex.delete();
            }
            tex = spare.remove(name);
            if (tex != null) {
                tex.delete();
            }
        }
    }

    private void delete() {
        releaseTargets();
        staticTextures.forEach(Tex::delete);
        programs.values().forEach(Prog::delete);
        if (shaders != null) {
            shaders.delete();
        }
        if (shadows != null) {
            shadows.delete();
        }
        grid.delete();
        glDeleteVertexArrays(vao);
        Arrays.fill(BOUND, 0);
    }

    // ---------------------------------------------------------------- textures

    /** Puts a texture on its fixed unit. Nothing else touches these units, so this is only needed when one changes. */
    static void bind(String name, Tex tex) {
        bind(name, tex.target, tex.id);
    }

    private static void bind(String name, int target, int id) {
        int unit = Units.texture(name);
        BOUND[unit - Units.FIRST] = id;
        glActiveTexture(GL_TEXTURE0 + unit);
        glBindTexture(target, id);
        glBindSampler(unit, 0);
        glActiveTexture(GL_TEXTURE0);
    }

    private static final Map<String, String> IMAGE_TEXTURES = new HashMap<>();

    static {
        for (String name : Units.IMAGES.keySet()) {
            IMAGE_TEXTURES.put(name, switch (name) {
                case "shaftHistoryImg" -> "shaftHistorySampler";
                case "airFroxelImg" -> "airFroxelSampler";
                case "groundMapImg" -> "groundMapSampler";
                default -> name.replace("colorimg", "colortex");
            });
        }
    }

    /** All of ours at once where the driver can, else one by one. */
    private void bindAll() {
        boolean together = GL.getCapabilities().OpenGL44 && !TraceFX.PLAIN;
        int[] images = new int[Units.IMAGES.size()];
        textures.forEach((name, tex) -> put(name, tex, together));
        Units.IMAGES.forEach((name, unit) -> {
            Tex tex = textures.get(IMAGE_TEXTURES.get(name));
            images[unit] = tex.id;
            if (!together && !TraceFX.PLAIN) {
                glBindImageTexture(unit, tex.id, 0, tex.target == GL_TEXTURE_3D, 0, GL_READ_WRITE, tex.format);
            }
        });
        put("tfxVoxels", grid.voxels(), together);
        put("tfxSections", grid.sections(), together);
        if (grid.records() != null) {
            put("tfxRecordData", grid.records(), together);
        }
        if (BlockIds.texture() != null) {
            put("tfxAtlasInfo", BlockIds.texture(), together);
        }
        if (together) {
            // This one belongs to the game, which may have deleted it. It is bound right before each use.
            BOUND[Units.texture("tfxDepthA") - Units.FIRST] = 0;
            glBindTextures(Units.FIRST, BOUND);
            glBindSamplers(Units.FIRST, new int[BOUND.length]);
            glBindImageTextures(0, images);
        }
        Minecraft mc = Minecraft.getInstance();
        bind("tfxAtlas", GL_TEXTURE_2D, mc.getTextureManager().getTexture(net.minecraft.client.renderer.texture.TextureAtlas.LOCATION_BLOCKS).getId());
        int light = ((dev.tracefx.mixin.LightTextureAccess) mc.gameRenderer.lightTexture()).tracefx$texture().getId();
        bind("lightmap", GL_TEXTURE_2D, light);
        bind("rcLightmap", GL_TEXTURE_2D, light);
    }

    private static void put(String name, Tex tex, boolean later) {
        Integer unit = Units.TEXTURES.get(name);
        if (unit != null) {
            if (later) {
                BOUND[unit - Units.FIRST] = tex.id;
            } else {
                bind(name, tex);
            }
        }
    }

    // ---------------------------------------------------------------- the frame

    private void beginFrame(Minecraft mc) {
        target = mc.getMainRenderTarget();
        boolean numbered = BlockIds.tick();
        STATE.save();
        if (numbered) {
            grid.reset();
        }
        if (target.width != width || target.height != height) {
            STATE.units();
            resize(target.width, target.height);
        }
        glBindFramebuffer(GL_FRAMEBUFFER, target.frameBufferId);
        attach(textures.get("colortex0"), textures.get("colortex2"), textures.get("colortex3"), textures.get("colortex14"));
        captured = true;
        drawBuffers(4);
        float[] zero = new float[4];
        for (int i = 0; i < 4; i++) {
            glClearBufferfv(GL_COLOR, i, zero);
        }
        drawBuffers(1);
        outputs = 1;
        translucentPending = false;
        skyCopied = false;
        weatherDrawn = false;
        STATE.restore();
        // The game binds its framebuffer before this, but not necessarily through the call we listen to.
        boundFbo = STATE.drawFbo();
    }

    private static void attach(Tex... colors) {
        for (int i = 0; i < 4; i++) {
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0 + i, GL_TEXTURE_2D, i < colors.length ? colors[i].id : 0, 0);
        }
    }

    /** Gives the game its framebuffer back as it was. */
    private void release() {
        if (captured) {
            int previous = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
            detach();
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, previous);
        }
    }

    /** The same, and leaves it bound. */
    private void detach() {
        if (captured) {
            captured = false;
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, target.frameBufferId);
            glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, target.getColorTextureId(), 0);
            for (int i = 1; i < 4; i++) {
                glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0 + i, GL_TEXTURE_2D, 0, 0);
            }
            drawBuffers(1);
        }
    }

    private void prepare(Camera camera, float partial, Matrix4f view, Matrix4f projection) {
        Minecraft mc = Minecraft.getInstance();
        FrameState.update(camera, partial, view, projection, cleanProjection == null ? projection : cleanProjection);
        STATE.save();
        glBindVertexArray(vao);
        if (BlockIds.texture() != null) {
            Measure.mark("blocks");
            grid.update(mc.level, camera.getBlockPosition(), TraceFX.testing());
        }
        Measure.mark("prepare");
        bindAll();
        FrameUniforms.forget();
        FrameUniforms.upload();
        if (shadows != null) {
            Measure.mark("shadow");
            shadows.update(camera, partial, VoxelGrid.corner(camera.getBlockPosition()), grid.revision(), FrameUniforms::upload);
        }
        Vec3 block = Vec3.atLowerCornerOf(camera.getBlockPosition());
        if (programs.containsKey("ground_map") && (groundRevision != grid.revision() || !groundCamera.equals(block))) {
            groundRevision = grid.revision();
            groundCamera = block;
            Measure.mark("ground");
            programs.get("ground_map").dispatch(16, 16, 1);
        }
        STATE.restore();
        if (shadows != null) {
            Measure.mark("entity_shadow");
            shadows.drawEntities(camera, partial, mc.renderBuffers().bufferSource());
        }
        Measure.mark("world");
    }

    private void sky(float partial, Matrix4f view, Matrix4f projection) {
        Measure.mark("sky");
        STATE.save();
        glBindVertexArray(vao);
        Prog sky = programs.get("sky");
        sky.use();
        sky.set("renderStage", 1);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        STATE.restore();

        Minecraft mc = Minecraft.getInstance();
        float clear = 1.0f - mc.level.getRainLevel(partial);
        Matrix4f path = new Matrix4f(view).rotateY((float) (-Math.PI / 2.0))
                .rotateZ((float) Math.toRadians(Options.number("sunPathRotation"))).rotateX((float) (FrameState.skyAngle * 2.0 * Math.PI));
        RenderSystem.depthMask(false);
        RenderSystem.enableBlend();
        RenderSystem.blendFuncSeparate(GlStateManager.SourceFactor.SRC_ALPHA, GlStateManager.DestFactor.ONE,
                GlStateManager.SourceFactor.ONE, GlStateManager.DestFactor.ZERO);
        var modelView = RenderSystem.getModelViewStack();
        modelView.pushPose();
        modelView.setIdentity();
        modelView.mulPoseMatrix(path);
        RenderSystem.applyModelViewMatrix();
        RenderSystem.setShaderColor(1.0f, 1.0f, 1.0f, clear);
        skyStage = 2;
        quad(SUN, 30.0f, 100.0f, 0.0f, 0.0f, 1.0f, 1.0f);
        skyStage = 3;
        int moon = mc.level.getMoonPhase();
        float u = moon % 4 / 4.0f;
        float v = moon / 4 % 2 / 2.0f;
        quad(MOON, 20.0f, -100.0f, u, v, u + 0.25f, v + 0.5f);
        skyStage = 0;
        modelView.popPose();
        RenderSystem.applyModelViewMatrix();
        float stars = mc.level.getStarBrightness(partial) * clear;
        if (stars > 0.0f && !Options.on("NIGHT_SKY")) {
            RenderSystem.setShaderColor(stars, stars, stars, stars);
            VertexBuffer buffer = ((LevelRendererAccess) mc.levelRenderer).tracefx$stars();
            buffer.bind();
            buffer.drawWithShader(path, projection, GameRenderer.getPositionShader());
            VertexBuffer.unbind();
        }
        RenderSystem.setShaderColor(1.0f, 1.0f, 1.0f, 1.0f);
        RenderSystem.disableBlend();
        RenderSystem.defaultBlendFunc();
        RenderSystem.depthMask(true);
        Measure.mark("world");
    }

    private void quad(ResourceLocation texture, float size, float y, float u0, float v0, float u1, float v1) {
        RenderSystem.setShader(() -> shaders.sky());
        RenderSystem.setShaderTexture(0, texture);
        BufferBuilder builder = Tesselator.getInstance().getBuilder();
        builder.begin(VertexFormat.Mode.QUADS, DefaultVertexFormat.POSITION_TEX_COLOR);
        if (y > 0.0f) {
            builder.vertex(-size, y, -size).uv(u0, v0).color(-1).endVertex();
            builder.vertex(size, y, -size).uv(u1, v0).color(-1).endVertex();
            builder.vertex(size, y, size).uv(u1, v1).color(-1).endVertex();
            builder.vertex(-size, y, size).uv(u0, v1).color(-1).endVertex();
        } else {
            builder.vertex(-size, y, size).uv(u1, v1).color(-1).endVertex();
            builder.vertex(size, y, size).uv(u0, v1).color(-1).endVertex();
            builder.vertex(size, y, -size).uv(u0, v0).color(-1).endVertex();
            builder.vertex(-size, y, -size).uv(u1, v0).color(-1).endVertex();
        }
        BufferUploader.drawWithShader(builder.end());
    }

    /** Keeps the depth of everything behind the water and glass. Raw GL, state saved by the caller. */
    private void beforeTranslucent() {
        if (translucentPending) {
            translucentPending = false;
            copyMainDepth("depthtex1");
        }
    }

    /** What new chunks fade in from, see chunk_fade.fsh.glsl. */
    private void copySky() {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, target.frameBufferId);
        glActiveTexture(GL_TEXTURE0 + Units.texture("tfxSky"));
        glBindTexture(GL_TEXTURE_2D, textures.get("tfxSky").id);
        glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 0, 0, width, height);
        glActiveTexture(GL_TEXTURE0);
    }

    private void copyMainDepth(String name) {
        glBindVertexArray(vao);
        into(textures.get(name));
        glViewport(0, 0, width, height);
        copyDepth(target.getDepthTextureId());
    }

    /** Draws a depth texture into the bound framebuffer. */
    static void copyDepth(int texture) {
        if (copyDepth == null) {
            // Works as a color copy and, for the shadow map, as a depth copy.
            copyDepth = Prog.draw("copy_depth", ShaderSource.program("/tracefx/full.vsh.glsl", false, ""),
                    ShaderSource.program("/tracefx/copy_depth.fsh.glsl", false, ""));
        }
        bind("tfxDepthA", GL_TEXTURE_2D, texture);
        if (instance != null) {
            glBindVertexArray(instance.vao);
        }
        copyDepth.use();
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }

    private void into(Tex... colors) {
        Integer[] ids = new Integer[colors.length];
        for (int i = 0; i < ids.length; i++) {
            ids[i] = colors[i].id;
        }
        Integer known = framebuffers.get(Arrays.asList(ids));
        if (known != null) {
            glBindFramebuffer(GL_FRAMEBUFFER, known);
            return;
        }
        int fbo = glGenFramebuffers();
        framebuffers.put(List.of(ids), fbo);
        glBindFramebuffer(GL_FRAMEBUFFER, fbo);
        attach(colors);
        drawBuffers(colors.length);
    }

    /** The game clears the depth before the hand, so the hand is alone in it. */
    private void handDepth() {
        into(textures.get("depthtex0"), textures.get("depthtex1"));
        glViewport(0, 0, width, height);
        bind("tfxDepthA", GL_TEXTURE_2D, target.getDepthTextureId());
        programs.get("hand_depth").use();
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }

    /** Draws a full-screen pass. A buffer that is read and written at once is swapped with its spare. */
    private void pass(String name, float scale, String... results) {
        Prog program = programs.get(name);
        if (program == null) {
            return;
        }
        Tex[] colors = new Tex[results.length];
        for (int i = 0; i < results.length; i++) {
            colors[i] = spare.getOrDefault(results[i], textures.get(results[i]));
        }
        into(colors);
        glViewport(0, 0, Math.max(1, (int) (colors[0].width * scale)), Math.max(1, (int) (colors[0].height * scale)));
        program.use();
        glDrawArrays(GL_TRIANGLES, 0, 3);
        for (int i = 0; i < results.length; i++) {
            if (spare.containsKey(results[i])) {
                spare.put(results[i], textures.put(results[i], colors[i]));
                bind(results[i], colors[i]);
            }
        }
    }

    private void groups(String name, int x, int y, int z) {
        Prog program = programs.get(name);
        if (program != null) {
            program.dispatch(x, y, z);
        }
    }

    private void screenGroups(String name, float scale, int local) {
        groups(name, (int) Math.ceil(Math.ceil(width * scale) / local), (int) Math.ceil(Math.ceil(height * scale) / local), 1);
    }

    private void composite() {
        glBindVertexArray(vao);
        Measure.mark("depth");
        handDepth();
        bindAll();
        int eye = FrameUniforms.integer("isEyeInWater");
        if (Water.anywhere()) {
            Measure.mark("shore");
            screenGroups("shore_map", 0.5f, 8);
            groups("shore_water", 16, 16, 1);
            groups("shore_land", 16, 16, 1);
            if (eye != 1) {
                Measure.mark("water");
                pass("water", 1.0f, "colortex0");
            }
        }
        Measure.mark("bloom");
        if (programs.containsKey("bloom_bright")) {
            pass("bloom_bright", 1.0f, "colortex1");
            mips("colortex1");
            pass("bloom_combine", 0.5f, "colortex1");
        }
        boolean small = Options.on("WORLD_SHAFTS") && Options.on("SHADOWS") && Options.integer("WORLD_SHAFT_MODE") == 0;
        Measure.mark("air");
        if (eye != 1 && eye != 2) {
            groups("air_froxels", small ? 12 : 10, small ? 54 : 45, 1);
        }
        pass("air", 0.5f, "colortex11");
        Measure.mark("clouds");
        screenGroups("cloud_mask", 0.25f, 8);
        screenGroups("cloud_mask_near", 0.25f, 8);
        Measure.mark("shafts");
        screenGroups("world_shafts", 0.5f, 8);
        Measure.mark("edges");
        pass("edges", 1.0f, "colortex0");
        if (specks(eye)) {
            Measure.mark("specks");
            screenGroups("storm", 1.0f, 16);
            groups("storm_grains", 4, 4, 10);
        }
        if (FrameState.overworldSky && eye != 1) {
            Measure.mark("clouds");
            screenGroups("clouds", 0.5f, 8);
        }
        if (windborne(eye)) {
            Measure.mark("weather_fx");
            screenGroups("weather_fx", 0.5f, 8);
        }
        Measure.mark("scene");
        pass("scene", 1.0f, "colortex0");
        Measure.mark("aa");
        pass("aa1", 1.0f, "colortex2");
        pass("aa2", 1.0f, "colortex2");
        if (antialiasing >= 2) {
            pass("aa3", 1.0f, "colortex0", "colortex12");
        } else {
            pass("aa3", 1.0f, "colortex0");
        }

        Measure.mark("final");
        detach();
        glBindFramebuffer(GL_FRAMEBUFFER, target.frameBufferId);
        glViewport(0, 0, width, height);
        programs.get("final").use();
        glDrawArrays(GL_TRIANGLES, 0, 3);
        Measure.mark("effects");
        if (weatherDrawn) {
            Effects.weatherLayer(textures.get("weather"));
        }
        Effects.draw(textures.get("depthtex1").id);
    }

    /** False when sand grains and motes would find nothing to draw: the conditions of storm.csh, those that vary softly a little wider. */
    private boolean specks(int eye) {
        if (FrameUniforms.get("stormAmount") > 0.0f) {
            return true;
        }
        if (eye != 0) {
            return false;
        }
        if (end) {
            return !Options.on("FX_END_DUST");
        }
        float dark = 1.0f - FrameUniforms.integer("eyeBrightnessSmooth", 1) / 240.0f;
        float dry = 1.0f - FrameUniforms.get("rainStrength");
        float blossoms = (FrameUniforms.get("airBiomeFlower") + FrameUniforms.get("airBiomeCherry")) * FrameUniforms.get("skyWeatherShown");
        return FrameState.overworldSky && (blossoms * dry > 0.019f || FrameUniforms.get("airBiomeSwamp") * dry > 0.019f || dark > 0.4f);
    }

    /** False when weather_fx.csh would find no dust, sand or snow in the wind. */
    private static boolean windborne(int eye) {
        return FrameState.overworldSky && eye == 0 && FrameUniforms.integer("eyeBrightnessSmooth", 1) > 36
                && (FrameUniforms.get("stormAmount") > 0.0f || FrameUniforms.get("airClimateWarm") > 1.0e-3f
                || FrameUniforms.get("blizzardAmount") > 1.0e-3f);
    }

    private void mips(String name) {
        glActiveTexture(GL_TEXTURE0 + Units.texture(name));
        glGenerateMipmap(GL_TEXTURE_2D);
        glActiveTexture(GL_TEXTURE0);
    }

    /** Null when the graphics driver can run the shaders, else the reason in the language file. */
    static String driverProblem() {
        var caps = GL.getCapabilities();
        if (TraceFX.PLAIN) {
            int units = glGetInteger(org.lwjgl.opengl.GL20C.GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS);
            TraceFX.LOG.info("Drawing without compute shaders on {}, OpenGL {}, {} texture units, {} in a shader", glGetString(GL_RENDERER),
                    glGetString(GL_VERSION), units, glGetInteger(org.lwjgl.opengl.GL20C.GL_MAX_TEXTURE_IMAGE_UNITS));
            if (units < Units.FIRST + Units.TEXTURES.size()) {
                return "eomcraft_atmosphere.problem.driver";
            }
        }
        return (TraceFX.PLAIN ? caps.OpenGL41 : caps.OpenGL43) ? null : "eomcraft_atmosphere.problem.driver";
    }
}
