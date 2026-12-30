package dev.tracefx;

import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.reflect.TypeToken;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import net.minecraftforge.fml.loading.FMLPaths;

/** The options that Trace declares in its settings files, plus the values the player changed. */
public final class Options {
    public static final class Option {
        public final String name;
        public final boolean toggle;
        public final String defaultValue;
        public final List<String> values;

        Option(String name, boolean toggle, String defaultValue, List<String> values) {
            this.name = name;
            this.toggle = toggle;
            this.defaultValue = defaultValue;
            this.values = values;
        }
    }

    /** Options of Trace features this mod leaves out: colored block light and bounce light. */
    private static final Set<String> FORCED_OFF = Set.of("RC", "RCPG_PATH_TRACED", "FLOOD_LIGHT", "RC_HANDHELD_LIGHT",
            "RC_COLORED_LIGHT", "RC_LIGHT_CACHE");
    /** What needs compute shaders and has no other way to be drawn. */
    private static final Set<String> COMPUTE_ONLY = Set.of("AIR_FROXELS", "WORLD_SHAFTS", "BIOME_MOTES", "WATER_WAKES", "DESERT_DUST");
    private static final Pattern VALUE = Pattern.compile("^#define (\\w+) (\\S+) // \\[(.*)]\\s*$");
    private static final Pattern CONST = Pattern.compile("^const (int|float) (\\w+) = (\\S+); // \\[(.*)]\\s*$");
    private static final Pattern TOGGLE = Pattern.compile("^(//)?#define (\\w+)\\s*$");
    private static final Set<String> NOT_OPTIONS = Set.of("SETTINGS_GLSL", "KIT_SETTINGS_GLSL");

    /** One page of the settings screen: option names, and names of further pages in brackets. */
    public record Page(String name, List<String> entries) {
    }

    private static final Map<String, Option> OPTIONS = new LinkedHashMap<>();
    private static final Map<String, Page> PAGES = new LinkedHashMap<>();
    private static final Map<String, List<String>> PROFILES = new LinkedHashMap<>();
    private static final Map<String, String> CHANGED = new TreeMap<>();
    private static boolean enabled = true;

    private Options() {
    }

    public static void load() {
        for (String file : List.of("/lib/settings.glsl", "/lib/post/kit_settings.glsl", "/tracefx/effect_settings.glsl")) {
            for (String line : ShaderSource.read(file).split("\n")) {
                if (line.startsWith("#if defined TRACE_END") || line.startsWith("#if STYLE == 1")) {
                    break;
                }
                Matcher m = VALUE.matcher(line);
                if (m.matches()) {
                    add(new Option(m.group(1), false, m.group(2), List.of(m.group(3).trim().split("\\s+"))));
                    continue;
                }
                m = CONST.matcher(line);
                if (m.matches()) {
                    add(new Option(m.group(2), false, m.group(3), List.of(m.group(4).trim().split("\\s+"))));
                    continue;
                }
                m = TOGGLE.matcher(line);
                if (m.matches() && !NOT_OPTIONS.contains(m.group(2))) {
                    add(new Option(m.group(2), true, m.group(1) == null ? "true" : "false", List.of("true", "false")));
                }
            }
        }
        loadPages();
        Path path = path();
        if (!Files.exists(path)) {
            // The settings from when this mod was called TraceFX.
            path = path.resolveSibling("tracefx.json");
        }
        if (Files.exists(path)) {
            try {
                Map<String, String> read = new Gson().fromJson(Files.readString(path), new TypeToken<Map<String, String>>() { }.getType());
                if (read != null) {
                    enabled = !"false".equals(read.remove("enabled"));
                    read.forEach((name, value) -> {
                        Option option = OPTIONS.get(name);
                        if (option != null && option.values.contains(value)) {
                            CHANGED.put(name, value);
                        }
                    });
                }
            } catch (IOException | RuntimeException e) {
                TraceFX.LOG.error("Could not read {}, using the defaults", path, e);
            }
        }
    }

    private static void loadPages() {
        String text = ShaderSource.read("/shaders.properties").replaceAll("\\\\\\s*\n", " ");
        for (String line : text.split("\n")) {
            int split = line.indexOf('=');
            if (split < 0) {
                continue;
            }
            String key = line.substring(0, split).trim();
            List<String> values = List.of(line.substring(split + 1).trim().split("\\s+"));
            if (key.startsWith("profile.")) {
                PROFILES.put(key.substring(8), values);
            } else if (key.equals("screen") || key.startsWith("screen.") && !key.endsWith(".columns")) {
                String name = key.equals("screen") ? "" : key.substring(7);
                List<String> entries = new ArrayList<>();
                for (String value : values) {
                    if (value.startsWith("[")) {
                        if (!value.contains("RC") && !value.contains("INFORMATION")) {
                            entries.add(value);
                        }
                    } else if (option(value) != null) {
                        entries.add(value);
                    }
                }
                PAGES.put(name, new Page(name, entries));
            }
        }
    }

    public static Page page(String name) {
        return PAGES.get(name);
    }

    public static Map<String, Page> pages() {
        return PAGES;
    }

    public static List<String> profiles() {
        return List.copyOf(PROFILES.keySet());
    }

    /** The values a profile sets, without the options this mod leaves out. */
    private static Map<String, String> profileValues(String profile) {
        Map<String, String> out = new LinkedHashMap<>();
        for (String token : PROFILES.get(profile)) {
            int split = token.indexOf('=');
            String name = split > 0 ? token.substring(0, split) : token.startsWith("!") ? token.substring(1) : token;
            String value = split > 0 ? token.substring(split + 1) : token.startsWith("!") ? "false" : "true";
            Option option = option(name);
            if (option != null) {
                // The profiles write 1.0 where the option list says 1.00.
                for (String known : option.values) {
                    if (known.equals(value) || !option.toggle && Double.parseDouble(known) == Double.parseDouble(value)) {
                        out.put(name, known);
                    }
                }
            }
        }
        return out;
    }

    public static void applyProfile(String profile) {
        profileValues(profile).forEach(Options::set);
    }

    /** The profile whose values are all in place, or null. */
    public static String currentProfile() {
        for (String profile : PROFILES.keySet()) {
            if (profileValues(profile).entrySet().stream().allMatch(e -> get(e.getKey()).equals(e.getValue()))) {
                return profile;
            }
        }
        return null;
    }

    private static void add(Option option) {
        OPTIONS.putIfAbsent(option.name, option);
    }

    public static void save() {
        Map<String, String> out = new LinkedHashMap<>();
        out.put("enabled", Boolean.toString(enabled));
        out.putAll(CHANGED);
        try {
            Files.writeString(path(), new GsonBuilder().setPrettyPrinting().create().toJson(out));
        } catch (IOException e) {
            TraceFX.LOG.error("Could not save {}", path(), e);
        }
    }

    private static Path path() {
        return FMLPaths.CONFIGDIR.get().resolve("eomcraft_atmosphere.json");
    }

    public static boolean enabled() {
        return enabled;
    }

    public static void setEnabled(boolean value) {
        enabled = value;
    }

    private static boolean forcedOff(String name) {
        return FORCED_OFF.contains(name) || TraceFX.PLAIN && COMPUTE_ONLY.contains(name);
    }

    public static Option option(String name) {
        return forcedOff(name) ? null : OPTIONS.get(name);
    }

    public static String get(String name) {
        if (forcedOff(name)) {
            return "false";
        }
        Option option = OPTIONS.get(name);
        if (option == null) {
            throw new IllegalArgumentException("Unknown option " + name);
        }
        return CHANGED.getOrDefault(name, option.defaultValue);
    }

    public static void set(String name, String value) {
        if (OPTIONS.get(name).defaultValue.equals(value)) {
            CHANGED.remove(name);
        } else {
            CHANGED.put(name, value);
        }
    }

    public static void reset() {
        CHANGED.clear();
    }

    public static Map<String, String> snapshot() {
        return new TreeMap<>(CHANGED);
    }

    /** The values that Trace's shaders are built from. The effects read theirs while drawing. */
    static Map<String, String> pipelineSnapshot() {
        Map<String, String> out = new TreeMap<>(CHANGED);
        out.keySet().removeIf(name -> name.startsWith("FX_") && !name.equals("FX_END_DUST"));
        return out;
    }

    public static void restore(Map<String, String> values) {
        CHANGED.clear();
        CHANGED.putAll(values);
    }

    public static boolean on(String name) {
        return get(name).equals("true");
    }

    public static int integer(String name) {
        return Integer.parseInt(get(name));
    }

    public static float number(String name) {
        return Float.parseFloat(get(name));
    }

    /** Rewrites the option lines of a settings file with the current values. */
    static String apply(String source) {
        List<String> out = new ArrayList<>();
        boolean active = true;
        for (String line : source.split("\n", -1)) {
            if (line.startsWith("#if defined TRACE_END") || line.startsWith("#if STYLE == 1")) {
                active = false;
            }
            if (active) {
                Matcher m = VALUE.matcher(line);
                if (m.matches()) {
                    line = "#define " + m.group(1) + " " + get(m.group(1));
                } else if ((m = CONST.matcher(line)).matches()) {
                    line = "const " + m.group(1) + " " + m.group(2) + " = " + get(m.group(2)) + ";";
                } else if ((m = TOGGLE.matcher(line)).matches() && !NOT_OPTIONS.contains(m.group(2))) {
                    line = (on(m.group(2)) ? "" : "//") + "#define " + m.group(2);
                }
            }
            out.add(line);
        }
        return String.join("\n", out);
    }
}
