package dev.tracefx;

import com.mojang.blaze3d.platform.InputConstants;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import net.minecraft.ChatFormatting;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.FogRenderer;
import net.minecraft.client.renderer.texture.TextureAtlas;
import net.minecraft.network.chat.Component;
import net.neoforged.api.distmarker.Dist;
import net.neoforged.bus.api.IEventBus;
import net.neoforged.fml.ModContainer;
import net.neoforged.fml.common.Mod;
import net.neoforged.fml.loading.FMLPaths;
import net.neoforged.fml.loading.LoadingModList;
import net.neoforged.neoforge.client.event.ClientPlayerNetworkEvent;
import net.neoforged.neoforge.client.event.ClientTickEvent;
import net.neoforged.neoforge.client.event.ModelEvent;
import net.neoforged.neoforge.client.event.RegisterKeyMappingsEvent;
import net.neoforged.neoforge.client.event.RenderLevelStageEvent;
import net.neoforged.neoforge.client.event.ViewportEvent;
import net.neoforged.neoforge.client.event.RenderFrameEvent;
import net.neoforged.neoforge.client.event.RenderGuiEvent;
import net.neoforged.neoforge.client.event.TextureAtlasStitchedEvent;
import net.neoforged.neoforge.client.gui.IConfigScreenFactory;
import net.neoforged.neoforge.common.NeoForge;
import net.neoforged.neoforge.event.TagsUpdatedEvent;
import net.neoforged.neoforge.event.level.ChunkEvent;
import org.lwjgl.glfw.GLFW;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@Mod(value = TraceFX.ID, dist = Dist.CLIENT)
public final class TraceFX {
    public static final String ID = "eomcraft_atmosphere";
    public static final Logger LOG = LoggerFactory.getLogger("Eomcraft Atmosphere");
    /** The mod Chunks Fade In, which only works on Sodium's chunks. */
    public static final boolean CHUNK_FADE = loaded("chunksfadein");
    public static final boolean SODIUM = loaded("sodium");
    public static final boolean DUMP = Boolean.getBoolean("tracefx.dump");
    /** Development only: everything that moves by itself stands still, to compare pictures. */
    static final boolean FROZEN = Boolean.getBoolean("tracefx.freeze");
    /**
     * For macOS, whose OpenGL ends at 4.1: no compute shaders, storage buffers or fixed units in the shaders. Trace's own
     * ways without compute are used where it has them, the rest stays off. -Dtracefx.plain=true does the same elsewhere.
     */
    public static final boolean PLAIN = Minecraft.ON_OSX || Boolean.getBoolean("tracefx.plain");
    private static final String TEST = System.getProperty("tracefx.autotest", "");
    private static final KeyMapping TOGGLE = new KeyMapping("key.eomcraft_atmosphere.toggle", InputConstants.Type.KEYSYM, GLFW.GLFW_KEY_K, "key.categories.eomcraft_atmosphere");
    private static final KeyMapping SETTINGS = new KeyMapping("key.eomcraft_atmosphere.settings", InputConstants.Type.KEYSYM, GLFW.GLFW_KEY_O, "key.categories.eomcraft_atmosphere");
    private static final KeyMapping MEASURE = new KeyMapping("key.eomcraft_atmosphere.measure", InputConstants.Type.KEYSYM, GLFW.GLFW_KEY_I, "key.categories.eomcraft_atmosphere");
    private static int errors;
    private static String problem;
    private static boolean checked;

    public TraceFX(IEventBus bus, ModContainer container) {
        Options.load();
        container.registerExtensionPoint(IConfigScreenFactory.class, (mod, parent) -> new OptionsScreen(parent));
        bus.addListener((RegisterKeyMappingsEvent event) -> {
            event.register(TOGGLE);
            event.register(SETTINGS);
            event.register(MEASURE);
        });
        bus.addListener((ModelEvent.BakingCompleted event) -> BlockIds.markDirty());
        bus.addListener((TextureAtlasStitchedEvent event) -> {
            if (event.getAtlas().location().equals(TextureAtlas.LOCATION_BLOCKS)) {
                BlockIds.markDirty();
            }
        });
        NeoForge.EVENT_BUS.addListener((TagsUpdatedEvent event) -> BlockIds.markDirty());
        NeoForge.EVENT_BUS.addListener(TraceFX::stage);
        NeoForge.EVENT_BUS.addListener(TraceFX::fog);
        NeoForge.EVENT_BUS.addListener((RenderFrameEvent.Pre event) -> Measure.begin());
        NeoForge.EVENT_BUS.addListener((RenderFrameEvent.Post event) -> Measure.end());
        NeoForge.EVENT_BUS.addListener((RenderGuiEvent.Post event) -> Measure.draw(event.getGuiGraphics()));
        NeoForge.EVENT_BUS.addListener((ChunkEvent.Load event) -> Water.loaded(event.getLevel(), event.getChunk()));
        NeoForge.EVENT_BUS.addListener((ChunkEvent.Unload event) -> Water.unloaded(event.getLevel(), event.getChunk()));
        NeoForge.EVENT_BUS.addListener(TraceFX::fogColor);
        NeoForge.EVENT_BUS.addListener((ClientTickEvent.Post event) -> tick(Minecraft.getInstance()));
        NeoForge.EVENT_BUS.addListener((ClientPlayerNetworkEvent.LoggingIn event) -> {
            if (Options.enabled() && problem() != null) {
                event.getPlayer().sendSystemMessage(Component.translatable(problem()).withStyle(ChatFormatting.YELLOW));
            }
        });
        if (testing()) {
            NeoForge.EVENT_BUS.addListener((ClientTickEvent.Post event) -> AutoTest.tick(TEST));
        }
    }

    private static void stage(RenderLevelStageEvent event) {
        RenderLevelStageEvent.Stage stage = event.getStage();
        if (!Pipeline.drawing()) {
            if (stage == RenderLevelStageEvent.Stage.AFTER_BLOCK_ENTITIES) {
                Effects.solidDone(false);
            } else if (stage == RenderLevelStageEvent.Stage.AFTER_LEVEL) {
                Measure.mark("effects");
                Effects.draw(0);
                Measure.mark("game");
            }
            return;
        }
        if (stage == RenderLevelStageEvent.Stage.AFTER_SKY) {
            Pipeline.setPhase(Phase.WORLD);
        } else if (stage == RenderLevelStageEvent.Stage.AFTER_ENTITIES) {
            Pipeline.setPhase(Phase.BLOCK_ENTITIES);
        } else if (stage == RenderLevelStageEvent.Stage.AFTER_BLOCK_ENTITIES) {
            Pipeline.solidDone();
        } else if (stage == RenderLevelStageEvent.Stage.AFTER_PARTICLES) {
            Pipeline.setPhase(Phase.WEATHER);
        } else if (stage == RenderLevelStageEvent.Stage.AFTER_LEVEL) {
            Pipeline.endLevel();
        }
    }

    private static void fog(ViewportEvent.RenderFog event) {
        float end = Pipeline.drawing() || event.getMode() != FogRenderer.FogMode.FOG_TERRAIN ? 0.0f : Effects.fogEnd();
        if (end > 0.0f && end < event.getFarPlaneDistance()) {
            event.setNearPlaneDistance(Math.min(event.getNearPlaneDistance(), 0.0f));
            event.setFarPlaneDistance(end);
            event.setCanceled(true);
        }
    }

    private static void fogColor(ViewportEvent.ComputeFogColor event) {
        if (!Pipeline.drawing()) {
            float[] rgb = {event.getRed(), event.getGreen(), event.getBlue()};
            Effects.fogColor(rgb);
            event.setRed(rgb[0]);
            event.setGreen(rgb[1]);
            event.setBlue(rgb[2]);
        }
    }

    private static void tick(Minecraft mc) {
        Effects.tick(mc);
        while (TOGGLE.consumeClick()) {
            setEnabled(!Options.enabled());
            if (mc.player != null) {
                String text = Options.enabled() ? notice() == null ? "eomcraft_atmosphere.on" : notice() : "eomcraft_atmosphere.off";
                mc.player.displayClientMessage(Component.translatable(text), true);
            }
        }
        while (SETTINGS.consumeClick()) {
            mc.setScreen(new OptionsScreen(null));
        }
        while (MEASURE.consumeClick()) {
            Measure.toggle();
        }
    }

    public static void setEnabled(boolean enabled) {
        Options.setEnabled(enabled);
        Options.save();
        reload();
    }

    /** After anything about the shaders changed. The sides of blocks are shaded differently, so chunks are built anew. */
    public static void reload() {
        Pipeline.retry();
        Minecraft mc = Minecraft.getInstance();
        if (!Options.enabled()) {
            Pipeline.free();
        }
        if (mc.level != null) {
            mc.levelRenderer.allChanged();
        }
    }

    static boolean loaded(String mod) {
        return LoadingModList.get().getModFileById(mod) != null;
    }

    /** The same, or that an Iris shader pack is in use, which can change at any time. */
    public static String notice() {
        return IrisCompat.packInUse() ? "eomcraft_atmosphere.iris" : problem();
    }

    /** What keeps the shaders from running at all, as a key of the language file, or null. */
    public static String problem() {
        if (!checked) {
            if (loaded("embeddium") || loaded("rubidium")) {
                problem = "eomcraft_atmosphere.problem.embeddium";
            } else {
                try {
                    problem = Pipeline.driverProblem();
                } catch (IllegalStateException e) {
                    // No graphics context on this thread. Ask again later.
                    return null;
                }
            }
            checked = true;
            if (problem != null) {
                LOG.warn("The shaders stay off: {}", problem);
            }
        }
        return problem;
    }

    /** While looking for mistakes in the shaders, all of them are collected instead of stopping at the first. */
    public static boolean collect(Exception e) {
        if (DUMP) {
            errors++;
            LOG.error("SHADERERROR {}", e.getMessage());
        }
        return DUMP;
    }

    /** Lists what a shader reads from outside the shared block, to notice values that nobody sets. */
    public static void check(String name, int program) {
        if (!DUMP) {
            return;
        }
        StringBuilder out = new StringBuilder();
        int samplers = 0;
        int count = org.lwjgl.opengl.GL20C.glGetProgrami(program, org.lwjgl.opengl.GL20C.GL_ACTIVE_UNIFORMS);
        for (int i = 0; i < count; i++) {
            java.nio.IntBuffer stackSize = org.lwjgl.BufferUtils.createIntBuffer(1);
            java.nio.IntBuffer stackType = org.lwjgl.BufferUtils.createIntBuffer(1);
            String uniform = org.lwjgl.opengl.GL20C.glGetActiveUniform(program, i, stackSize, stackType);
            int location = org.lwjgl.opengl.GL20C.glGetUniformLocation(program, uniform);
            // sampler2D, sampler3D, usampler2D, usampler3D
            if (List.of(0x8B5E, 0x8B5F, 0x8DD2, 0x8DD3).contains(stackType.get(0))) {
                samplers++;
            }
            if (location >= 0 && !Units.TEXTURES.containsKey(uniform) && !Units.IMAGES.containsKey(uniform)) {
                out.append(' ').append(uniform);
            }
        }
        LOG.info("UNIFORMS {}:{} textures {}", name, out, samplers);
    }

    static void failCollected() {
        if (errors > 0) {
            int count = errors;
            errors = 0;
            throw new IllegalStateException(count + " shaders have errors");
        }
    }

    static boolean testing() {
        return !TEST.isEmpty();
    }

    /** With -Dtracefx.dump=true every finished shader is written to the game folder, to look up lines from error messages. */
    public static void dump(String name, String source) {
        if (DUMP) {
            try {
                Path folder = Files.createDirectories(FMLPaths.GAMEDIR.get().resolve("tracefx-shaders"));
                Files.writeString(folder.resolve(name), source);
            } catch (IOException e) {
                LOG.warn("Could not write {}", name, e);
            }
        }
    }
}
