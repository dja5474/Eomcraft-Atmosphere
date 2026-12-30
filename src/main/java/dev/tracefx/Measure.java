package dev.tracefx;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL15C.*;
import static org.lwjgl.opengl.GL33C.*;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.Font;
import net.minecraft.client.gui.GuiGraphics;
import net.minecraft.network.chat.Component;
import net.minecraftforge.fml.ModList;

/**
 * Shows how long the graphics card and the processor spend on each part of a frame. While it is off it costs nothing.
 * Each part lasts from its {@link #mark} to the next one. The times of the graphics card are read some frames later,
 * when they are there, so that nothing ever waits for them.
 */
public final class Measure {
    private static final int FRAMES = 8;
    private static final int MARKS = 64;
    private static final long PERIOD = 1_000_000_000L;
    /** Milliseconds from which a part gets a line of its own. */
    private static final double WORTH = 0.01;

    private static final class Frame {
        final int[] queries = new int[MARKS];
        final String[] names = new String[MARKS];
        final long[] cpu = new long[MARKS];
        int count;
        boolean waiting;
    }

    private static final class Sum {
        double gpu;
        double cpu;
    }

    private record Row(Component name, double gpu, double cpu) {
    }

    private static boolean on;
    private static Frame[] frames;
    private static Frame current;
    private static int next;
    private static Map<String, Sum> sums = new HashMap<>();
    private static int measured;
    private static int drawn;
    private static long since;
    private static List<Row> rows = List.of();
    private static Row total;
    private static double interval;
    private static String card = "";
    /** Some drivers, like those of Apple, have no clock on the graphics card. */
    private static boolean clock;

    private Measure() {
    }

    public static boolean on() {
        return on;
    }

    public static void toggle() {
        on = !on;
        current = null;
        if (on) {
            frames = new Frame[FRAMES];
            for (int i = 0; i < FRAMES; i++) {
                frames[i] = new Frame();
                glGenQueries(frames[i].queries);
            }
            clock = glGetQueryi(GL_TIMESTAMP, GL_QUERY_COUNTER_BITS) > 0;
            card = String.valueOf(glGetString(GL_RENDERER));
            total = null;
            rows = List.of();
            restart();
        } else if (frames != null) {
            for (Frame frame : frames) {
                glDeleteQueries(frame.queries);
            }
            frames = null;
        }
    }

    private static void restart() {
        sums = new HashMap<>();
        measured = 0;
        drawn = 0;
        since = System.nanoTime();
    }

    static void begin() {
        if (!on) {
            return;
        }
        if (System.nanoTime() - since > PERIOD && measured > 0) {
            summarize();
            restart();
        }
        drawn++;
        next = (next + 1) % FRAMES;
        Frame frame = frames[next];
        if (frame.waiting && !collect(frame)) {
            // The graphics card is far behind. This frame is left out.
            current = null;
            return;
        }
        frame.count = 0;
        current = frame;
        mark("game");
    }

    /** Ends the part before and starts a new one. Parts with the same name are added up. */
    static void mark(String name) {
        Frame frame = current;
        if (frame == null || frame.count >= MARKS) {
            return;
        }
        if (clock) {
            glQueryCounter(frame.queries[frame.count], GL_TIMESTAMP);
        }
        frame.names[frame.count] = name;
        frame.cpu[frame.count++] = System.nanoTime();
    }

    static void end() {
        if (current != null) {
            mark("");
            current.waiting = true;
            current = null;
        }
    }

    private static boolean collect(Frame frame) {
        if (clock && glGetQueryObjecti(frame.queries[frame.count - 1], GL_QUERY_RESULT_AVAILABLE) == 0) {
            return false;
        }
        frame.waiting = false;
        long before = !clock ? 0L : glGetQueryObjectui64(frame.queries[0], GL_QUERY_RESULT);
        for (int i = 1; i < frame.count; i++) {
            long gpu = !clock ? 0L : glGetQueryObjectui64(frame.queries[i], GL_QUERY_RESULT);
            Sum sum = sums.computeIfAbsent(frame.names[i - 1], key -> new Sum());
            sum.gpu += (gpu - before) * 1.0e-6;
            sum.cpu += (frame.cpu[i] - frame.cpu[i - 1]) * 1.0e-6;
            before = gpu;
        }
        measured++;
        return true;
    }

    private static void summarize() {
        interval = (System.nanoTime() - since) * 1.0e-6 / drawn;
        List<Row> list = new ArrayList<>();
        double gpu = 0.0;
        double cpu = 0.0;
        double restGpu = 0.0;
        double restCpu = 0.0;
        for (Map.Entry<String, Sum> entry : sums.entrySet()) {
            double g = entry.getValue().gpu / measured;
            double c = entry.getValue().cpu / measured;
            gpu += g;
            cpu += c;
            if (g < WORTH && c < WORTH) {
                restGpu += g;
                restCpu += c;
            } else {
                list.add(new Row(name(entry.getKey()), g, c));
            }
        }
        list.sort((a, b) -> clock ? Double.compare(b.gpu, a.gpu) : Double.compare(b.cpu, a.cpu));
        list.add(new Row(name("rest"), restGpu, restCpu));
        rows = list;
        total = new Row(name("total"), gpu, cpu);
        if (TraceFX.testing()) {
            StringBuilder out = new StringBuilder(String.format(Locale.ROOT, "MEASURE frame %.3f", interval));
            sums.forEach((name, sum) -> out.append(String.format(Locale.ROOT, " | %s %.3f %.3f", name, sum.gpu / measured, sum.cpu / measured)));
            TraceFX.LOG.info("{}", out);
        }
    }

    private static Component name(String key) {
        return Component.translatable("eomcraft_atmosphere.measure." + key);
    }

    private static String ms(double value) {
        return String.format(Locale.ROOT, "%.2f", value);
    }

    static void draw(GuiGraphics graphics) {
        if (!on) {
            return;
        }
        Minecraft mc = Minecraft.getInstance();
        List<Component> head = new ArrayList<>();
        head.add(Component.translatable("eomcraft_atmosphere.measure"));
        if (total == null) {
            head.add(name("wait"));
        } else {
            head.add(Component.translatable("eomcraft_atmosphere.measure.frame", Math.round(1000.0 / interval), ms(interval)));
            head.add(name(!clock ? "no_clock" : total.gpu > interval * 0.85 ? "limit_gpu" : "limit_other"));
        }
        head.add(Component.literal(card));
        String profile = Options.currentProfile();
        StringBuilder setup = new StringBuilder(mc.getWindow().getWidth() + "x" + mc.getWindow().getHeight() + ", "
                + mc.options.getEffectiveRenderDistance() + " chunks, " + (Pipeline.active() ? profile == null ? "custom" : profile : "off"));
        for (String mod : List.of("sodium", "sable", "iris")) {
            if (TraceFX.loaded(mod)) {
                setup.append(", ").append(mod);
            }
        }
        setup.append(", ").append(ModList.get().getModFileById(TraceFX.ID).versionString());
        head.add(Component.literal(setup.toString()));

        Font font = mc.font;
        List<Row> lines = new ArrayList<>(rows);
        if (total != null) {
            lines.add(0, total);
        }
        int name = 0;
        int width = 0;
        for (Row row : lines) {
            name = Math.max(name, font.width(row.name));
        }
        int right = name + 45;
        width = right + 40;
        for (Component line : head) {
            width = Math.max(width, font.width(line));
        }
        int height = (head.size() + (lines.isEmpty() ? 0 : lines.size() + 1)) * 10;
        // In whole pixels of the screen, whatever the size of the rest of the interface, and never taller than the window.
        int fit = Math.min((mc.getWindow().getHeight() - 8) / (height + 8), (mc.getWindow().getWidth() - 8) / (width + 8));
        float scale = (float) (Math.max(1, Math.min(fit, mc.getWindow().getHeight() >= 1400 ? 3 : 2)) / mc.getWindow().getGuiScale());
        graphics.pose().pushPose();
        graphics.pose().translate(0.0f, 0.0f, 300.0f);
        graphics.pose().scale(scale, scale, 1.0f);
        graphics.fill(2, 2, width + 10, height + 8, 0xC0000000);
        int y = 6;
        for (Component line : head) {
            graphics.drawString(font, line, 6, y, 0xFFFFFFFF, false);
            y += 10;
        }
        if (!lines.isEmpty()) {
            columns(graphics, font, y, right, name("part"), "GPU ms", "CPU ms", 0xFFAAAAAA);
            for (Row row : lines) {
                y += 10;
                int color = row == total ? 0xFFFFFFFF : row.gpu >= 0.2 ? 0xFFFFB347 : row.gpu >= 0.05 ? 0xFFFFF0A0 : 0xFFC0C0C0;
                columns(graphics, font, y, right, row.name, clock ? ms(row.gpu) : "-", ms(row.cpu), color);
            }
        }
        graphics.pose().popPose();
    }

    private static void columns(GuiGraphics graphics, Font font, int y, int right, Component name, String gpu, String cpu, int color) {
        graphics.drawString(font, name, 6, y, color, false);
        graphics.drawString(font, gpu, 6 + right - font.width(gpu), y, color, false);
        graphics.drawString(font, cpu, 6 + right + 40 - font.width(cpu), y, color, false);
    }
}
