package dev.tracefx;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL13C.GL_TEXTURE0;
import static org.lwjgl.opengl.GL13C.glActiveTexture;
import static org.lwjgl.opengl.GL14C.glBlendFuncSeparate;
import static org.lwjgl.opengl.GL15C.*;
import static org.lwjgl.opengl.GL20C.glEnableVertexAttribArray;
import static org.lwjgl.opengl.GL30C.*;
import static org.lwjgl.opengl.GL31C.glDrawArraysInstanced;
import static org.lwjgl.opengl.GL33C.glVertexAttribDivisor;

import com.mojang.blaze3d.systems.RenderSystem;
import dev.tracefx.gl.GlState;
import dev.tracefx.gl.Prog;
import dev.tracefx.gl.Tex;
import java.nio.ByteBuffer;
import java.util.List;
import net.minecraft.client.Camera;
import net.minecraft.client.Minecraft;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.BlockPos;
import net.minecraft.util.Mth;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.LightLayer;
import net.minecraft.world.level.biome.Biome;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.level.material.FogType;
import net.minecraft.world.phys.Vec3;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.lwjgl.system.MemoryUtil;

/**
 * The weather, the portals and the End. These do not need Trace: they are drawn over the finished picture, so they also
 * work with the shaders off and over the picture of an Iris shader pack.
 */
public final class Effects {
    private static final int MAP = 128;
    private static final int NONE = 0;
    private static final int RAIN = 1;
    private static final int SNOW = 2;
    private static final int SAND = 3;
    private static final int UNIT_COLUMNS = 0;
    private static final int UNIT_DEPTH = 1;
    /** The modes of sprite.vsh.glsl. */
    private static final int SPRITE_SNOW = 0;
    private static final int SPRITE_SAND = 1;
    private static final int SPRITE_DUST = 2;
    private static final int SPRITE_SPLASH = 3;
    private static final int SPRITE_END = 4;
    private static final int SPRITE_NETHER = 5;
    private static final int SPRITE_BURST = 6;
    private static final int SPRITE_EMBER = 7;
    private static final int SPRITE_ASH = 8;
    private static final double PORTAL_REACH = 48.0;
    private static final GlState STATE = new GlState();
    /** Trace's own passes are running, which have already saved the state and will put it back. */
    static boolean inside;

    /** Things that move together and repeat in a box around the camera. */
    private static final class Drift {
        final float width;
        final float height;
        private double x;
        private double y;
        private double z;
        float vx;
        float vy;
        float vz;

        Drift(float width, float height) {
            this.width = width;
            this.height = height;
        }

        void move(double dt, double vx, double vy, double vz) {
            this.vx = (float) vx;
            this.vy = (float) vy;
            this.vz = (float) vz;
            x = (x + vx * dt) % width;
            z = (z + vz * dt) % width;
            // Counted on, because each turn gives the drops new places. After some hours it starts over.
            y = (y + vy * dt) % (height * 4096.0);
        }

        void apply(Prog prog) {
            double oy = camera.y - y;
            prog.set("box", width, height, width);
            prog.set("origin", (float) Mth.positiveModulo(camera.x - x, width), (float) Mth.positiveModulo(oy, height),
                    (float) Mth.positiveModulo(camera.z - z, width));
            prog.set("lap", Mth.floor(oy / height) & 4095);
            prog.set("velocity", vx, vy, vz);
        }
    }

    private static final Drift RAIN_FAR = new Drift(64.0f, 40.0f);
    private static final Drift RAIN_NEAR = new Drift(28.0f, 24.0f);
    private static final Drift FLAKES = new Drift(44.0f, 30.0f);
    private static final Drift GUSTS = new Drift(52.0f, 26.0f);
    private static final Drift GRAINS = new Drift(40.0f, 26.0f);
    private static final Drift DUST = new Drift(44.0f, 30.0f);

    private static final Drift EMBERS = new Drift(40.0f, 28.0f);
    private static final Drift ASHES = new Drift(36.0f, 26.0f);

    private static Prog streak;
    private static Prog sprite;
    private static Prog portal;
    private static Prog screen;
    private static Prog lava;
    private static Prog lavaSurface;
    private static int lavaVao;
    private static int lavaRows;
    private static int lavaCount;
    /** How much of the surroundings is lava, from 0 to 1, slowly following. */
    private static float lavaShare;
    private static int vao;
    private static Tex columns;
    private static ByteBuffer columnData;
    private static boolean failed;

    private static ClientLevel level;
    private static Vec3 camera = Vec3.ZERO;
    private static Matrix4f viewProj = new Matrix4f();
    private static Matrix4f view = new Matrix4f();
    private static float partial;
    private static boolean eyeInFluid;
    private static long lastNanos;
    private static double time;
    private static double dt;

    private static BlockPos mapCenter;
    private static int mapAge;
    private static boolean mapNew;
    /** How much of the surroundings gets each kind of weather, from 0 to 1. */
    private static final float[] SHARE = new float[4];
    private static final float[] SMOOTH = new float[4];
    private static float skyAccess = 1.0f;
    private static volatile boolean portalHidden;

    private Effects() {
    }

    // ---------------------------------------------------------------- what the rest of the mod asks

    private static boolean on(String option) {
        return !failed && Options.on(option);
    }

    /** True when the game must not draw its own rain and snow. */
    public static boolean replacesWeather() {
        return on("FX_RAIN") && surface(Minecraft.getInstance().level);
    }

    /** True when the game must not draw the blocks of Nether portals. Chunk building asks for this. */
    public static boolean hidesPortals() {
        return portalHidden;
    }

    /** How strong the sandstorm around the camera is. */
    static float sand() {
        return on("FX_SANDSTORM") ? Math.min(SMOOTH[SAND] * Options.number("FX_SANDSTORM_STRENGTH"), 1.0f) : 0.0f;
    }

    /** How strong the blizzard around the camera is. Snow needs a thunderstorm for that. */
    static float whiteout() {
        return on("FX_BLIZZARD") ? SMOOTH[SNOW] * Options.number("FX_BLIZZARD_STRENGTH") : 0.0f;
    }

    private static boolean surface(Level level) {
        return level != null && level.dimensionType().hasSkyLight() && !level.dimensionType().hasCeiling();
    }

    public static void blockChanged(BlockPos pos, BlockState before, BlockState after) {
        Portals.changed(pos, before, after, time);
        Lava.blockChanged(pos, before, after);
        Water.blockChanged(Minecraft.getInstance().level, pos, after);
    }

    // ---------------------------------------------------------------- every tick

    static void tick(Minecraft mc) {
        if (mc.level != level) {
            level = mc.level;
            mapCenter = null;
            Portals.clear();
            Lava.clear();
            lavaShare = 0.0f;
            for (int i = 0; i < 4; i++) {
                SHARE[i] = SMOOTH[i] = 0.0f;
            }
        }
        boolean hide = on("FX_NETHER_PORTAL") && !IrisCompat.packInUse();
        if (hide != portalHidden) {
            portalHidden = hide;
            if (level != null) {
                mc.levelRenderer.allChanged();
            }
        }
        if (level == null || mc.isPaused() || failed) {
            return;
        }
        Vec3 eye = mc.gameRenderer.getMainCamera().getPosition();
        if (on("FX_NETHER_PORTAL") || on("FX_PORTAL_GLOW") || on("FX_END_PORTAL_AIR")) {
            Portals.tick(level, eye, mc.options.getEffectiveRenderDistance() + 1, time);
        }
        if (on("FX_LAVA_SURFACE") || on("FX_LAVA_PARTICLES")) {
            Lava.tick(level, eye, time, on("FX_LAVA_PARTICLES") ? Options.number("FX_LAVA_PARTICLES_AMOUNT") : 0.0f);
            lavaShare += (Math.min(Lava.blocks / 6000.0f, 1.0f) - lavaShare) * 0.03f;
        }
        if (surface(level) && level.getRainLevel(1.0f) > 0.0f && (on("FX_RAIN") || on("FX_BLIZZARD") || on("FX_SANDSTORM"))) {
            BlockPos center = BlockPos.containing(eye);
            if (mapCenter == null || --mapAge <= 0 || mapCenter.distManhattan(center) > 8) {
                mapAge = 10;
                buildColumns(center);
            }
        }
        float rain = level.getRainLevel(1.0f);
        float thunder = level.getThunderLevel(1.0f);
        int sky = level.getBrightness(LightLayer.SKY, BlockPos.containing(eye));
        skyAccess += (Mth.clamp((sky - 2) / 10.0f, 0.0f, 1.0f) - skyAccess) * 0.08f;
        SMOOTH[SAND] += (SHARE[SAND] * rain - SMOOTH[SAND]) * 0.04f;
        SMOOTH[SNOW] += (SHARE[SNOW] * rain * thunder - SMOOTH[SNOW]) * 0.04f;
    }

    private static void buildColumns(BlockPos center) {
        if (columnData == null) {
            columnData = MemoryUtil.memAlloc(MAP * MAP * 8);
        }
        mapCenter = center.immutable();
        int[] count = new int[4];
        BlockPos.MutableBlockPos pos = new BlockPos.MutableBlockPos();
        int startX = center.getX() - MAP / 2 >> 2;
        int startZ = center.getZ() - MAP / 2 >> 2;
        for (int cx = startX; cx < startX + MAP / 4; cx++) {
            for (int cz = startZ; cz < startZ + MAP / 4; cz++) {
                boolean loaded = level.hasChunk(cx >> 2, cz >> 2);
                int kind = NONE;
                for (int i = 0; i < 16; i++) {
                    int x = (cx << 2) + (i & 3);
                    int z = (cz << 2) + (i >> 2);
                    int height = loaded ? level.getHeight(Heightmap.Types.MOTION_BLOCKING, x, z) : 0;
                    if (i == 0 && loaded) {
                        // Biomes come in cells of four blocks.
                        pos.set(x + 2, Math.max(height, center.getY()), z + 2);
                        kind = kind(level.getBiome(pos).value(), pos);
                    }
                    int at = ((z & MAP - 1) * MAP + (x & MAP - 1)) * 8;
                    columnData.putFloat(at, height).putFloat(at + 4, kind);
                }
                if (Math.abs((cx << 2) - center.getX()) < 24 && Math.abs((cz << 2) - center.getZ()) < 24) {
                    count[kind]++;
                }
            }
        }
        float all = Math.max(count[0] + count[1] + count[2] + count[3], 1);
        for (int i = 0; i < 4; i++) {
            SHARE[i] = count[i] / all;
        }
        mapNew = true;
    }

    private static int kind(Biome biome, BlockPos pos) {
        return switch (biome.getPrecipitationAt(pos)) {
            case RAIN -> RAIN;
            case SNOW -> SNOW;
            // Dry and hot: deserts, savannas and badlands.
            case NONE -> !biome.hasPrecipitation() && biome.getBaseTemperature() >= 1.0f ? SAND : NONE;
        };
    }

    // ---------------------------------------------------------------- every frame

    /** The world is about to be drawn, with these matrices. */
    public static void beginLevel(Camera eye, float partialTick, Matrix4f modelView, Matrix4f projection) {
        camera = eye.getPosition();
        partial = partialTick;
        view = new Matrix4f(modelView);
        viewProj = new Matrix4f(projection).mul(modelView);
        eyeInFluid = eye.getFluidInCamera() != FogType.NONE;
        long now = System.nanoTime();
        dt = lastNanos == 0 || Minecraft.getInstance().isPaused() ? 0.0 : Math.min((now - lastNanos) * 1.0e-9, 0.25);
        lastNanos = now;
        time = (time + dt) % 4096.0;
        if (TraceFX.FROZEN) {
            dt = 0.0;
            time = 100.0;
        }

        ClientLevel world = Minecraft.getInstance().level;
        double thunder = world.getThunderLevel(partial);
        double gust = 1.0 + 0.25 * Math.sin(time * 0.7) + 0.15 * Math.sin(time * 1.9);
        double slant = (1.2 + 4.5 * thunder) * gust;
        // The direction in which Trace lets the wind blow.
        double wx = 0.894;
        double wz = 0.447;
        RAIN_FAR.move(dt, wx * slant, -24.0, wz * slant);
        RAIN_NEAR.move(dt, wx * slant, -20.0, wz * slant);
        double cold = Math.min(whiteout(), 1.5);
        FLAKES.move(dt, wx * (0.6 + 13.0 * cold) * gust, -(1.6 + 2.6 * cold), wz * (0.6 + 13.0 * cold) * gust);
        GUSTS.move(dt, wx * 24.0 * gust, -1.6, wz * 24.0 * gust);
        GRAINS.move(dt, wx * 15.0 * gust, -1.2, wz * 15.0 * gust);
        DUST.move(dt, 0.10, 0.12, 0.06);
        EMBERS.move(dt, 0.35, 0.55, 0.18);
        ASHES.move(dt, 0.25, -0.30, 0.12);
    }

    private static boolean ready() {
        if (failed) {
            return false;
        }
        if (streak == null) {
            try {
                streak = load("streak");
                sprite = load("sprite");
                portal = load("portal");
                screen = load("screen");
                lava = load("lava");
                lavaSurface = load("lava_surface");
                vao = glGenVertexArrays();
                lavaVao = glGenVertexArrays();
                lavaRows = glGenBuffers();
                columns = Tex.create2D(GL_RG32F, MAP, MAP, false);
            } catch (RuntimeException e) {
                TraceFX.LOG.error("The weather and portal effects could not be used, the game draws its own", e);
                failed = true;
            }
        }
        return !failed;
    }

    private static Prog load(String name) {
        return Prog.draw("fx_" + name, ShaderSource.effect("/tracefx/fx/" + name + ".vsh.glsl"),
                ShaderSource.effect("/tracefx/fx/" + name + ".fsh.glsl"));
    }

    private static void open(boolean depth) {
        if (inside) {
            Pipeline.STATE.units();
        } else {
            STATE.save();
            STATE.units();
        }
        glBindVertexArray(vao);
        glEnable(GL_BLEND);
        blend(false);
        if (depth) {
            glEnable(GL_DEPTH_TEST);
            glDepthFunc(GL_LEQUAL);
        }
    }

    private static void close() {
        if (inside) {
            glDisable(GL_BLEND);
            glDisable(GL_DEPTH_TEST);
        } else {
            STATE.restore();
        }
    }

    private static void blend(boolean add) {
        glBlendFuncSeparate(GL_SRC_ALPHA, add ? GL_ONE : GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
    }

    private static void use(Prog prog, int worldDepth) {
        prog.use();
        prog.set("viewProj", viewProj);
        prog.set("time", (float) time);
        int x = Mth.floor(camera.x);
        int y = Mth.floor(camera.y);
        int z = Mth.floor(camera.z);
        prog.set("cameraBlock", x, y, z);
        prog.set("cameraFract", (float) (camera.x - x), (float) (camera.y - y), (float) (camera.z - z));
        prog.set("columnMap", UNIT_COLUMNS);
        prog.set("worldDepth", UNIT_DEPTH);
        prog.set("useWorldDepth", worldDepth != 0 ? 1 : 0);
        if (worldDepth != 0) {
            glActiveTexture(GL_TEXTURE0 + UNIT_DEPTH);
            glBindTexture(GL_TEXTURE_2D, worldDepth);
        }
        glActiveTexture(GL_TEXTURE0 + UNIT_COLUMNS);
        glBindTexture(GL_TEXTURE_2D, columns.id);
    }

    private static void quads(int count) {
        if (count > 0) {
            glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, count);
        }
    }

    /**
     * Before water and glass, which then lie over these as usual. With the shaders on, only the lava comes here, and gets
     * the fog and the rest of the look of the world.
     */
    static void solidDone(boolean trace) {
        if (IrisCompat.packInUse()) {
            return;
        }
        boolean portals = !trace && on("FX_NETHER_PORTAL") && !Portals.nether.isEmpty();
        boolean surface = on("FX_LAVA_SURFACE") && (Lava.changed || lavaCount > 0);
        if (!portals && !surface || !ready()) {
            return;
        }
        open(true);
        if (surface) {
            lavaSurface();
        }
        if (portals) {
            netherPortals(0, 1.0f);
        }
        close();
    }

    private static void lavaSurface() {
        glBindVertexArray(lavaVao);
        if (Lava.changed) {
            Lava.changed = false;
            int[] rows = Lava.rows();
            lavaCount = rows.length / 4;
            int before = glGetInteger(GL_ARRAY_BUFFER_BINDING);
            glBindBuffer(GL_ARRAY_BUFFER, lavaRows);
            glBufferData(GL_ARRAY_BUFFER, rows, GL_DYNAMIC_DRAW);
            glEnableVertexAttribArray(0);
            glVertexAttribIPointer(0, 4, GL_INT, 0, 0L);
            glVertexAttribDivisor(0, 1);
            glBindBuffer(GL_ARRAY_BUFFER, before);
        }
        if (lavaCount > 0) {
            use(lavaSurface, 0);
            // Trace and shader packs have fog of their own.
            boolean fog = !Pipeline.drawing() && !IrisCompat.packInUse();
            lavaSurface.set("fog", fog ? RenderSystem.getShaderFogStart() : 1.0e6f, fog ? RenderSystem.getShaderFogEnd() : 2.0e6f);
            glDisable(GL_CULL_FACE);
            quads(lavaCount);
        }
        glBindVertexArray(vao);
    }

    private static void lavaParticles(ClientLevel world, int worldDepth) {
        blend(false);
        if (world.dimension() == Level.NETHER) {
            float amount = Options.number("FX_LAVA_PARTICLES_AMOUNT") * (0.25f + 0.75f * lavaShare);
            use(sprite, worldDepth);
            sprite(SPRITE_ASH, 1.0f, 1.0f);
            ASHES.apply(sprite);
            quads((int) (1100 * amount));
            sprite(SPRITE_EMBER, 1.0f, 1.0f);
            EMBERS.apply(sprite);
            quads((int) (1300 * amount));
        }
        if (Lava.LIST.isEmpty()) {
            return;
        }
        use(lava, worldDepth);
        Vector3f right = view.positiveX(new Vector3f());
        Vector3f up = view.positiveY(new Vector3f());
        lava.set("right", right.x, right.y, right.z);
        lava.set("up", up.x, up.y, up.z);
        for (Lava.Bubble bubble : Lava.LIST) {
            float age = (float) (time - bubble.start());
            lava.set("anchor", (float) (bubble.x() - camera.x), (float) (bubble.y() - camera.y), (float) (bubble.z() - camera.z));
            lava.set("size", bubble.size());
            lava.set("life", Math.max(bubble.life(), 0.01f));
            lava.set("seed", bubble.seed());
            if (age < bubble.life()) {
                lava.set("kind", 0);
                lava.set("age", age);
                quads(1);
            } else {
                lava.set("age", age - bubble.life());
                lava.set("kind", 1);
                quads(1);
                if (bubble.size() > 0.0f) {
                    lava.set("kind", 2);
                    quads(bubble.size() > 0.35f ? 9 : 4);
                }
            }
        }
    }

    /**
     * Draws into the finished picture of the world.
     *
     * @param worldDepth with Trace the depth of the world, because the game's depth only holds the hand then, else 0
     */
    static void draw(int worldDepth) {
        ClientLevel world = Minecraft.getInstance().level;
        if (world == null || !ready()) {
            return;
        }
        boolean weather = surface(world) && world.getRainLevel(partial) > 0.0f && mapCenter != null && !eyeInFluid;
        boolean dust = world.dimension() == Level.END && on("FX_END_DUST") && !eyeInFluid;
        boolean sparks = !Portals.nether.isEmpty() || !Portals.end.isEmpty() || !Portals.BURSTS.isEmpty();
        boolean hot = on("FX_LAVA_PARTICLES") && !eyeInFluid && (world.dimension() == Level.NETHER || !Lava.LIST.isEmpty());
        boolean pack = IrisCompat.packInUse();
        if (!weather && !dust && !sparks && !hot && !pack) {
            return;
        }
        open(true);
        glBindFramebuffer(GL_FRAMEBUFFER, Minecraft.getInstance().getMainRenderTarget().frameBufferId);
        glViewport(0, 0, Minecraft.getInstance().getMainRenderTarget().width, Minecraft.getInstance().getMainRenderTarget().height);
        if (mapNew) {
            mapNew = false;
            glBindTexture(GL_TEXTURE_2D, columns.id);
            glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, MAP, MAP, GL_RG, GL_FLOAT, columnData);
        }
        if (pack && on("FX_LAVA_SURFACE")) {
            lavaSurface();
        }
        if (on("FX_NETHER_PORTAL") && !Portals.nether.isEmpty()) {
            if (worldDepth != 0 || pack) {
                // A shader pack keeps its own portal below, so ours covers more of it.
                netherPortals(worldDepth, pack ? 1.35f : 1.0f);
            }
            netherSparks(worldDepth);
        }
        if (!Portals.end.isEmpty()) {
            endPortals(worldDepth);
        }
        bursts(worldDepth);
        if (hot) {
            lavaParticles(world, worldDepth);
        }
        if (weather) {
            if (worldDepth == 0) {
                veil(world);
            }
            weather(world, worldDepth);
        }
        if (dust) {
            blend(true);
            use(sprite, worldDepth);
            sprite(SPRITE_DUST, 1.0f, 0.95f);
            DUST.apply(sprite);
            quads((int) (1400 * Options.number("FX_END_DUST_AMOUNT")));
        }
        close();
    }

    private static void sprite(int mode, float light, float strength) {
        Vector3f right = view.positiveX(new Vector3f());
        Vector3f up = view.positiveY(new Vector3f());
        sprite.set("right", right.x, right.y, right.z);
        sprite.set("up", up.x, up.y, up.z);
        sprite.set("mode", mode);
        sprite.set("light", light);
        sprite.set("strength", strength);
        sprite.set("seed", 0);
    }

    private static void weather(ClientLevel world, int worldDepth) {
        float rain = world.getRainLevel(partial);
        float light = Mth.clamp(0.25f + 0.85f * (world.getSkyDarken(partial) - 0.2f) / 0.8f, 0.25f, 1.0f);
        blend(false);
        if (on("FX_RAIN")) {
            float amount = Options.number("FX_RAIN_AMOUNT") * rain * (1.0f + 0.5f * world.getThunderLevel(partial));
            if (SHARE[RAIN] > 0.0f) {
                use(streak, worldDepth);
                streak.set("kind", (float) RAIN);
                streak.set("fadeBoth", 0);
                streak.set("colorA", 0.46f * light, 0.66f * light, light, 0.62f);
                streak.set("colorB", 0.66f * light, 0.82f * light, light, 0.80f);
                streak.set("widths", 0.035f, 0.085f);
                streak.set("lengths", 0.7f, 1.7f);
                RAIN_FAR.apply(streak);
                quads((int) (5200 * amount));
                streak.set("widths", 0.025f, 0.060f);
                RAIN_NEAR.apply(streak);
                quads((int) (900 * amount));
                use(sprite, worldDepth);
                sprite(SPRITE_SPLASH, light, 1.0f);
                RAIN_NEAR.apply(sprite);
                quads(5 * (int) (380 * amount));
            }
        }
        float cold = whiteout();
        if (SHARE[SNOW] > 0.0f && (on("FX_RAIN") || cold > 0.01f)) {
            float amount = (on("FX_RAIN") ? 2600 * Options.number("FX_RAIN_AMOUNT") : 0.0f) + 12000 * Math.min(cold, 2.0f);
            use(sprite, worldDepth);
            sprite(SPRITE_SNOW, 0.25f + 0.75f * light, 1.0f);
            FLAKES.apply(sprite);
            quads((int) (amount * rain));
            if (cold > 0.01f) {
                gusts(worldDepth, SNOW, cold, (int) (1100 * Math.min(cold, 2.0f)), 0.92f * light, 0.96f * light, light);
            }
        }
        float storm = on("FX_SANDSTORM") ? SMOOTH[SAND] * Options.number("FX_SANDSTORM_STRENGTH") : 0.0f;
        if (storm > 0.01f) {
            use(sprite, worldDepth);
            sprite(SPRITE_SAND, 0.3f + 0.7f * light, 1.0f);
            GRAINS.apply(sprite);
            quads((int) (1500 * Math.min(storm, 2.0f)));
            gusts(worldDepth, SAND, storm, (int) (1700 * Math.min(storm, 2.0f)), 0.96f * light, 0.82f * light, 0.58f * light);
        }
    }

    /** Thin lines that show the wind. */
    private static void gusts(int worldDepth, int kind, float strength, int count, float r, float g, float b) {
        use(streak, worldDepth);
        streak.set("kind", (float) kind);
        streak.set("fadeBoth", 1);
        float alpha = Math.min(strength, 1.0f);
        streak.set("colorA", r, g, b, 0.35f * alpha);
        streak.set("colorB", r, g, b, 0.75f * alpha);
        streak.set("widths", 0.012f, 0.035f);
        streak.set("lengths", 0.8f, 3.2f);
        GUSTS.apply(streak);
        quads(count);
    }

    /** Without Trace nothing else colors the sky in a storm. */
    private static void veil(ClientLevel world) {
        float light = Mth.clamp(0.12f + 0.88f * (world.getSkyDarken(partial) - 0.2f) / 0.8f, 0.12f, 1.0f);
        float sand = Math.min(sand(), 1.0f);
        float snow = Math.min(whiteout(), 1.0f);
        if (sand + snow < 0.01f) {
            return;
        }
        use(screen, 0);
        screen.set("mode", 2);
        screen.set("inverseViewProj", new Matrix4f(viewProj).invert());
        if (sand > 0.01f) {
            screen.set("veil", 0.78f * light, 0.56f * light, 0.30f * light, 0.85f * sand);
            glDrawArrays(GL_TRIANGLES, 0, 3);
        }
        if (snow > 0.01f) {
            screen.set("veil", 0.74f * light, 0.82f * light, 0.92f * light, 0.80f * snow);
            glDrawArrays(GL_TRIANGLES, 0, 3);
        }
    }

    private static void anchor(Prog prog, BlockPos pos) {
        prog.set("anchor", (float) (pos.getX() - camera.x), (float) (pos.getY() - camera.y), (float) (pos.getZ() - camera.z));
        prog.set("seed", (int) (pos.asLong() * 0x9E3779B97F4A7C15L >>> 48));
    }

    private static boolean tooFar(BlockPos pos, double reach) {
        return pos.distToCenterSqr(camera) > reach * reach;
    }

    private static void netherPortals(int worldDepth, float strength) {
        blend(false);
        use(portal, worldDepth);
        portal.set("kind", 0);
        portal.set("strength", strength);
        for (Portals.Nether block : Portals.nether) {
            // The side that faces the camera. Seen from there, the swirl always turns the same way.
            double way = block.alongX() ? camera.z - block.pos().getZ() - 0.5 : camera.x - block.pos().getX() - 0.5;
            float sign = way < 0.0 ? -1.0f : 1.0f;
            portal.set("out3", block.alongX() ? 0.0f : sign, 0.0f, block.alongX() ? sign : 0.0f);
            portal.set("rect", block.u(), block.v(), block.halfWidth(), block.halfHeight());
            anchor(portal, block.pos());
            quads(1);
        }
    }

    private static void netherSparks(int worldDepth) {
        blend(true);
        use(sprite, worldDepth);
        sprite(SPRITE_NETHER, 1.0f, 0.9f);
        for (Portals.Nether block : Portals.nether) {
            if (!tooFar(block.pos(), PORTAL_REACH)) {
                sprite.set("extent", block.alongX() ? 0.0f : 1.0f, 0.0f, block.alongX() ? 1.0f : 0.0f);
                anchor(sprite, block.pos());
                quads(2);
            }
        }
    }

    private static void endPortals(int worldDepth) {
        List<BlockPos> blocks = Portals.end;
        blend(true);
        use(portal, worldDepth);
        portal.set("strength", 1.0f);
        for (int kind = 1; kind <= 2; kind++) {
            if (on(kind == 1 ? "FX_PORTAL_GLOW" : "FX_END_PORTAL_AIR")) {
                portal.set("kind", kind);
                for (BlockPos pos : blocks) {
                    if (!tooFar(pos, PORTAL_REACH)) {
                        anchor(portal, pos);
                        quads(kind == 1 ? 1 : 3);
                    }
                }
            }
        }
        if (on("FX_PORTAL_GLOW")) {
            blend(false);
            use(sprite, worldDepth);
            sprite(SPRITE_END, 1.0f, 1.0f);
            for (BlockPos pos : blocks) {
                if (!tooFar(pos, PORTAL_REACH)) {
                    anchor(sprite, pos);
                    quads(5);
                }
            }
        }
    }

    private static void bursts(int worldDepth) {
        if (Portals.BURSTS.isEmpty() || !on("FX_PORTAL_GLOW")) {
            return;
        }
        blend(false);
        use(sprite, worldDepth);
        sprite(SPRITE_BURST, 1.0f, 1.0f);
        for (Portals.Burst burst : Portals.BURSTS) {
            anchor(sprite, burst.pos());
            float wide = burst.wide() ? 1.0f : 0.35f;
            sprite.set("extent", wide, 0.2f, wide);
            sprite.set("age", (float) (time - burst.start()));
            quads(burst.count());
        }
    }

    // ---------------------------------------------------------------- the End sky and the layer for vanilla weather

    /** Draws the End sky in place of the game's. Returns false when the game or a shader pack should draw it. */
    public static boolean endSky() {
        if (!on("FX_END_SKY") || IrisCompat.packInUse() || !ready()) {
            return false;
        }
        open(false);
        glDisable(GL_BLEND);
        use(screen, 0);
        screen.set("mode", 0);
        screen.set("inverseViewProj", new Matrix4f(viewProj).invert());
        glDrawArrays(GL_TRIANGLES, 0, 3);
        close();
        return true;
    }

    /** Lays the game's own rain and snow, drawn into a texture of their own, over the picture. */
    static void weatherLayer(Tex layer) {
        if (!ready()) {
            return;
        }
        open(true);
        glBlendFuncSeparate(GL_ONE, GL_ONE_MINUS_SRC_ALPHA, GL_ZERO, GL_ONE);
        glBindFramebuffer(GL_FRAMEBUFFER, Minecraft.getInstance().getMainRenderTarget().frameBufferId);
        screen.use();
        screen.set("mode", 1);
        screen.set("layer", 0);
        glBindTexture(GL_TEXTURE_2D, layer.id);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        close();
    }

    // ---------------------------------------------------------------- fog, only without Trace, which has its own

    /** How far the storms let the eye see, or 0 when there is none. */
    static float fogEnd() {
        float storm = Math.max(Math.min(sand(), 1.0f), Math.min(whiteout(), 1.6f)) * skyAccess;
        return storm < 0.02f || eyeInFluid ? 0.0f : Mth.lerp(Math.min(storm, 1.0f), 220.0f, sand() > whiteout() ? 62.0f : 44.0f);
    }

    /** The color of the fog in the storms, mixed into the game's. */
    static void fogColor(float[] rgb) {
        if (level == null || eyeInFluid) {
            return;
        }
        float light = Mth.clamp(0.12f + 0.88f * (level.getSkyDarken(partial) - 0.2f) / 0.8f, 0.12f, 1.0f);
        mix(rgb, sand() * skyAccess * 0.92f, 0.86f * light, 0.66f * light, 0.40f * light);
        mix(rgb, Math.min(whiteout(), 1.0f) * skyAccess * 0.9f, 0.78f * light, 0.85f * light, 0.94f * light);
    }

    private static void mix(float[] rgb, float share, float r, float g, float b) {
        rgb[0] += (r - rgb[0]) * share;
        rgb[1] += (g - rgb[1]) * share;
        rgb[2] += (b - rgb[2]) * share;
    }
}
