package dev.tracefx;

import java.util.HashMap;
import java.util.Map;
import net.minecraft.client.Minecraft;
import net.minecraft.network.chat.Component;

/** Names and explanations of Trace's options: Trace's own English file, with a Korean one on top. */
final class OptionNames {
    private static final Map<String, String> ENGLISH = read("/lang/en_us.lang");
    private static final Map<String, String> KOREAN = read("/lang/ko_kr.lang");

    private OptionNames() {
    }

    private static Map<String, String> read(String file) {
        Map<String, String> out = new HashMap<>();
        for (String line : ShaderSource.read(file).split("\n")) {
            int split = line.indexOf('=');
            if (split > 0) {
                out.put(line.substring(0, split).trim(), line.substring(split + 1).trim());
            }
        }
        return out;
    }

    private static String find(String key) {
        String korean = Minecraft.getInstance().getLanguageManager().getSelected().equals("ko_kr") ? KOREAN.get(key) : null;
        return korean != null ? korean : ENGLISH.get(key);
    }

    private static Component text(String key, String fallback) {
        String found = find(key);
        return Component.literal(found == null ? fallback : found);
    }

    static Component option(String name) {
        return text("option." + name, name);
    }

    static Component page(String name) {
        return text("screen." + name, name);
    }

    static Component profile(String name) {
        return text("profile." + name, name);
    }

    static Component value(Options.Option option, String value) {
        if (option.toggle) {
            return Component.translatable(value.equals("true") ? "options.on" : "options.off");
        }
        return text("value." + option.name + "." + value, value);
    }

    /** The explanation for "option.X", "screen.X" or "profile.X", or null. */
    static Component comment(String key) {
        String found = find(key + ".comment");
        return found == null ? null : Component.literal(found);
    }
}
