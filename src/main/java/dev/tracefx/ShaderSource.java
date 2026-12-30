package dev.tracefx;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Loads the GLSL files of Trace from the jar, resolves includes, applies the options and rewrites the parts that only
 * exist in an Iris shader pack: loose uniforms become one uniform block, textures get fixed units, and the old gl_*
 * vertex names become variables that {@link TraceShaders} fills in.
 */
public final class ShaderSource {
    private static final String ROOT = "/assets/eomcraft_atmosphere/pack";
    private static final Pattern INCLUDE = Pattern.compile("^\\s*#include \"(/[^\"]+)\"\\s*$");
    private static final Pattern PLAIN_UNIFORM = Pattern.compile("^\\s*uniform\\s+(?:bool|int|float|[ib]?vec[234]|mat[234])\\s+\\w+\\s*;.*$");
    private static final Pattern SAMPLER = Pattern.compile("^\\s*uniform\\s+(u?sampler[23]D)\\s+(\\w+)\\s*;.*$");
    private static final Pattern IMAGE = Pattern.compile("^\\s*layout\\((\\w+)\\)\\s*uniform\\s+(\\w+\\s+)?(u?image[23]D)\\s+(\\w+)\\s*;.*$");
    private static final Pattern FIXED_FUNCTION = Pattern.compile(
            "\\bgl_(Vertex|Color|Normal|MultiTexCoord0|MultiTexCoord1|TextureMatrix|NormalMatrix|ModelViewMatrix|ProjectionMatrix)\\b");
    public static final String VERSION = TraceFX.PLAIN ? "#version 410 core\n" : "#version 430 core\n";
    private static final String HEADER = """
            #define TRACEFX 1
            #define MC_VERSION 12101
            #define MC_RENDER_STAGE_SKY 1
            #define MC_RENDER_STAGE_SUN 2
            #define MC_RENDER_STAGE_MOON 3
            #define MC_RENDER_STAGE_STARS 4
            #define IRIS_FEATURE_BLOCK_EMISSION_ATTRIBUTE 1
            """;

    private ShaderSource() {
    }

    public static byte[] bytes(String path) {
        try (InputStream in = ShaderSource.class.getResourceAsStream(ROOT + path)) {
            if (in == null) {
                throw new IOException("Missing file " + path);
            }
            return in.readAllBytes();
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    public static String read(String path) {
        return new String(bytes(path), StandardCharsets.UTF_8).replace("\r\n", "\n");
    }

    /** A complete shader: version, defines, the uniform block and the file. */
    public static String program(String path, boolean end, String defines) {
        return VERSION + body(path, end, defines);
    }

    /** A shader of the effects, which work without Trace and so without its uniform block. */
    public static String effect(String path) {
        StringBuilder out = new StringBuilder("#version 330 core\n");
        include(path, out, 0);
        return out.toString();
    }

    /** The same without the version line, to append to a shader that already has one. */
    public static String body(String path, boolean end, String defines) {
        return body(path, end, defines, null);
    }

    /** With a second file placed after the uniform block and before the main one. */
    public static String body(String path, boolean end, String defines, String shim) {
        StringBuilder out = new StringBuilder(HEADER);
        if (TraceFX.PLAIN) {
            out.append("#define TFX_PLAIN 1\n");
        }
        if (end) {
            out.append("#define TRACE_END 1\n");
        }
        if (Options.on("FX_END_DUST")) {
            out.append("#define FX_END_DUST 1\n");
        }
        out.append(defines).append(FrameUniforms.block(end));
        if (shim != null) {
            include(shim, out, 0);
        }
        include(path, out, 0);
        return out.toString();
    }

    /** A single file, to append to a shader. */
    static String part(String path) {
        StringBuilder out = new StringBuilder();
        include(path, out, 0);
        return out.toString();
    }

    /** Renames Trace's main function, so that another one can prepare its inputs and call it. */
    static String renameMain(String source) {
        // The one of the file placed in front, when it has one, comes first and stays.
        int own = source.contains("void tfx_traceMain();") ? source.indexOf("void main() {") + 1 : 0;
        return source.substring(0, own) + source.substring(own).replace("void main() {", "void tfx_traceMain() {");
    }

    /** Replaces a line of Trace's code, and complains when it is not there. */
    public static String patch(String source, String from, String to) {
        if (!source.contains(from)) {
            throw new IllegalStateException("Nothing to patch: " + from);
        }
        return source.replace(from, to);
    }

    private static void include(String path, StringBuilder out, int depth) {
        if (depth > 32) {
            throw new IllegalStateException("Include loop at " + path);
        }
        String source = read(path);
        if (path.endsWith("settings.glsl")) {
            source = Options.apply(source);
        }
        for (String line : source.split("\n")) {
            Matcher m = INCLUDE.matcher(line);
            if (m.matches()) {
                // The /lib/rc files hold the bounce light and colored block light, which this mod leaves out.
                if (!m.group(1).startsWith("/lib/rc/")) {
                    include(m.group(1), out, depth + 1);
                }
            } else {
                out.append(rewrite(line, path.startsWith("/tracefx/"))).append('\n');
            }
        }
    }

    private static String rewrite(String line, boolean own) {
        if (line.startsWith("#version") || line.startsWith("#extension")
                || !own && PLAIN_UNIFORM.matcher(line).matches()) {
            return "";
        }
        Matcher m = SAMPLER.matcher(line);
        if (m.matches()) {
            Integer unit = Units.TEXTURES.get(m.group(2));
            return unit == null || TraceFX.PLAIN ? line : "layout(binding = " + unit + ") uniform " + m.group(1) + " " + m.group(2) + ";";
        }
        m = IMAGE.matcher(line);
        if (m.matches()) {
            Integer unit = Units.IMAGES.get(m.group(4));
            if (unit == null) {
                // Belongs to the bounce light. TraceFX.check finds it when something still uses it.
                return line;
            }
            return "layout(" + m.group(1) + ", binding = " + unit + ") uniform " + (m.group(2) == null ? "" : m.group(2))
                    + m.group(3) + " " + m.group(4) + ";";
        }
        if (line.startsWith("const float stormAmount = 0.0;")) {
            // The name is taken by the uniform block, where it is 0 without a sky. A macro of that name would do as well,
            // but Veil moves macros to the top of Sodium's shaders, and there it breaks the block.
            return "";
        }
        if (line.startsWith("in vec2 mc_Entity;") || line.startsWith("in vec4 at_midBlock;")) {
            return "";
        }
        return FIXED_FUNCTION.matcher(line).replaceAll("tfx_$1").replaceAll("\\bftransform\\(\\)", "tfx_ftransform()");
    }
}
