package dev.tracefx;

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.world.Difficulty;
import net.minecraft.world.level.GameRules;
import net.minecraft.world.level.GameType;
import net.minecraft.world.level.LevelSettings;
import net.minecraft.world.level.WorldDataConfiguration;
import net.minecraft.world.level.levelgen.WorldOptions;
import net.minecraft.world.level.levelgen.presets.WorldPresets;

/**
 * Development only: plays a script in a new world, started with -Dtracefx.autotest=file. Lines are "wait ticks",
 * "cmd command", "shot name", "opt NAME value", "enabled true", "screen page", "third", "quit".
 */
final class AutoTest {
    private static List<String> script;
    private static int line;
    private static int wait;
    private static boolean settling;
    private static int quiet;
    private static int settled;
    private static int chunks;

    private AutoTest() {
    }

    static void tick(String file) {
        Minecraft mc = Minecraft.getInstance();
        if (script == null) {
            if (!(mc.screen instanceof TitleScreen) || mc.getOverlay() != null) {
                return;
            }
            try {
                script = Files.readAllLines(Path.of(file));
            } catch (IOException e) {
                throw new IllegalStateException(e);
            }
            if (script.get(0).equals("compile")) {
                for (String line : script.subList(1, script.size())) {
                    TraceFX.LOG.info("CHECK {}", line);
                    Options.reset();
                    boolean end = false;
                    for (String part : line.split(" ")) {
                        if (part.equals("end")) {
                            end = true;
                        } else if (part.contains("=")) {
                            Options.set(part.substring(0, part.indexOf('=')), part.substring(part.indexOf('=') + 1));
                        } else {
                            Options.applyProfile(part);
                        }
                    }
                    Pipeline.compileCheck(end);
                }
                Options.reset();
                mc.stop();
                return;
            }
            if (script.get(0).startsWith("world ")) {
                mc.options.pauseOnLostFocus = false;
                mc.createWorldOpenFlows().openWorld(script.get(0).substring(6), () -> { });
                wait = 20;
                return;
            }
            String seed = script.get(0).startsWith("seed ") ? script.get(0).substring(5) : "12345";
            mc.options.pauseOnLostFocus = false;
            mc.createWorldOpenFlows().createFreshLevel("scene",
                    new LevelSettings("test", GameType.CREATIVE, false, Difficulty.PEACEFUL, true, new GameRules(), WorldDataConfiguration.DEFAULT),
                    new WorldOptions(Long.parseLong(seed), true, false), WorldPresets::createNormalWorldDimensions, mc.screen);
            wait = 60;
            return;
        }
        if (mc.player == null || mc.level == null || line >= script.size() || --wait > 0) {
            return;
        }
        if (settling) {
            quiet = mc.levelRenderer.hasRenderedAllSections() && mc.level.getChunkSource().getLoadedChunksCount() == chunks ? quiet + 1 : 0;
            chunks = mc.level.getChunkSource().getLoadedChunksCount();
            if (quiet < 25 && ++settled < 600) {
                return;
            }
            settling = false;
        }
        String[] parts = script.get(line++).split(" ", 2);
        String argument = parts.length > 1 ? parts[1] : "";
        switch (parts[0]) {
            case "wait" -> wait = Integer.parseInt(argument);
            case "cmd" -> mc.player.connection.sendUnsignedCommand(argument);
            case "size" -> {
                String[] size = argument.split(" ");
                mc.getWindow().setWindowed(Integer.parseInt(size[0]), Integer.parseInt(size[1]));
            }
            case "settle" -> {
                settling = true;
                quiet = 0;
                settled = 0;
            }
            case "tex" -> Pipeline.dumpTexture(argument, new File(mc.gameDirectory, "screenshots/" + argument + ".raw").toPath());
            case "ubo" -> {
                try {
                    Files.writeString(new File(mc.gameDirectory, "screenshots/" + argument + ".txt").toPath(), "biome " + mc.level.getBiome(mc.player.blockPosition()) + "\n" + FrameUniforms.describe());
                } catch (IOException e) {
                    throw new IllegalStateException(e);
                }
            }
            case "opt" -> {
                String[] pair = argument.split(" ");
                Options.set(pair[0], pair[1]);
                TraceFX.reload();
            }
            case "profile" -> {
                Options.applyProfile(argument);
                TraceFX.reload();
            }
            case "enabled" -> {
                Options.setEnabled(argument.equals("true"));
                TraceFX.reload();
            }
            case "hud" -> mc.options.hideGui = argument.equals("false");
            case "third" -> mc.options.setCameraType(net.minecraft.client.CameraType.THIRD_PERSON_BACK);
            case "first" -> mc.options.setCameraType(net.minecraft.client.CameraType.FIRST_PERSON);
            case "fly" -> mc.player.getAbilities().flying = true;
            case "screen" -> mc.setScreen(argument.equals("off") ? null : argument.equals("main") ? new OptionsScreen(null) : new OptionsScreen(null, argument));
            case "shot" -> {
                TraceFX.LOG.info("shot {} fps {}", argument, mc.getFps());
                Screenshot.grab(new File(mc.gameDirectory, "."), argument + ".png", mc.getMainRenderTarget(), text -> { });
                wait = 5;
            }
            case "irispack" -> {
                try {
                    Class<?> api = Class.forName("net.irisshaders.iris.api.v0.IrisApi");
                    Object config = api.getMethod("getConfig").invoke(api.getMethod("getInstance").invoke(null));
                    Class.forName("net.irisshaders.iris.api.v0.IrisApiConfig").getMethod("setShadersEnabledAndApply", boolean.class)
                            .invoke(config, argument.equals("true"));
                } catch (ReflectiveOperationException e) {
                    throw new IllegalStateException(e);
                }
            }
            case "measure" -> Measure.toggle();
            case "quit" -> mc.stop();
            default -> { }
        }
    }
}
