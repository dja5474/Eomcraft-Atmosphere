package dev.tracefx;

import net.minecraft.client.Minecraft;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.world.level.Level;

/** Trace's chunk shaders in the form Sodium expects, or rather Embeddium and Rubidium, its versions for Forge. Sodium builds its shaders anew whenever the chunks are reloaded. */
public final class SodiumShaders {
    private static final String IMPORTS = "#import <sodium:include/chunk_vertex.glsl>\n#import <sodium:include/chunk_matrices.glsl>\n";
    /** Both descend from Sodium 0.5, but their chunk vertices are packed differently. */
    private static final String FAMILY = TraceFX.loaded("embeddium") ? "#define TFX_EMBEDDIUM\n" : "#define TFX_RUBIDIUM\n";
    private static boolean inside;
    private static boolean translucent;
    private static boolean discard;

    private SodiumShaders() {
    }

    public static void beginLayer(Object options) {
        inside = false;
        try {
            Object pass = options.getClass().getMethod("pass").invoke(options);
            translucent = (boolean) pass.getClass().getMethod("isReverseOrder").invoke(pass);
            discard = (boolean) pass.getClass().getMethod("supportsFragmentDiscard").invoke(pass);
            inside = true;
        } catch (ReflectiveOperationException e) {
            TraceFX.LOG.error("This version of Sodium is not supported, chunks keep their normal look", e);
        }
    }

    public static void endLayer(Object program) {
        if (inside && TraceFX.PLAIN && program != null && Pipeline.active()) {
            try {
                Units.connect((int) program.getClass().getMethod("handle").invoke(program));
            } catch (ReflectiveOperationException e) {
                TraceFX.LOG.error("This version of Sodium is not supported, chunks may look wrong", e);
            }
        }
        inside = false;
    }

    /** The source to use for one of Sodium's shader files, or null to keep it. */
    public static String replace(ResourceLocation name) {
        if (!inside || !Pipeline.active() || !name.getPath().startsWith("blocks/block_layer_opaque")) {
            return null;
        }
        Level level = Minecraft.getInstance().level;
        boolean end = level != null && level.dimension() == Level.END;
        try {
            String source = name.getPath().endsWith(".vsh") ? vertex(end) : fragment(end);
            TraceFX.dump("sodium_" + (translucent ? "translucent" : discard ? "cutout" : "solid") + name.getPath().substring(name.getPath().length() - 4), source);
            return source;
        } catch (RuntimeException e) {
            TraceFX.LOG.error("Could not prepare the chunk shaders for Sodium", e);
            return null;
        }
    }

    private static String vertex(boolean end) {
        String path = translucent ? "/program/gbuffers/water.vsh.glsl" : "/program/gbuffers/terrain.vsh.glsl";
        String source = ShaderSource.body(path, end, FAMILY, "/tracefx/sodium.vsh.glsl");
        if (!translucent && Options.on("WAVING_PLANTS")) {
            // Without a normal the block under a corner is not certain, so neighbors have to move alike.
            source = ShaderSource.patch(source, "mod(floor(blockCenter.xz), 1024.0)", "mod(blockCenter.xz, 1024.0)");
            source = ShaderSource.patch(source, "0.4 * WaveHash(ground)", "0.4 * WaveNoise(ground / 3.0)");
        }
        return ShaderSource.VERSION + IMPORTS + ShaderSource.renameMain(source)
                + (TraceFX.CHUNK_FADE ? ShaderSource.part("/tracefx/chunk_fade.vsh.glsl") : "") + ShaderSource.part("/tracefx/sodium_main.vsh.glsl");
    }

    private static String fragment(boolean end) {
        String defines = "#define gtexture u_BlockTex\n" + (discard ? "#define alphaTestRef TfxCutoff()\n"
                : translucent ? "#define alphaTestRef 0.004\n" : "#define TERRAIN_SOLID\n");
        String source;
        String main;
        if (translucent) {
            source = ShaderSource.body("/program/gbuffers/water.fsh.glsl", end, defines, "/tracefx/sodium.fsh.glsl");
            source = ShaderSource.patch(source, "in vec3 normal;", "vec3 normal;");
            main = "    normal = TfxFaceNormal();\n";
        } else {
            source = ShaderSource.body("/program/gbuffers/terrain.fsh.glsl", end, defines, "/tracefx/sodium.fsh.glsl");
            source = ShaderSource.patch(source, "in vec3 surfaceNormal;", "vec3 surfaceNormal;");
            source = ShaderSource.patch(source, "in vec3 surfaceLighting;", "vec3 surfaceLighting;\nfloat tfxPlant;");
            source = ShaderSource.patch(source, "surfacePlant > 0.5", "tfxPlant > 0.5");
            // The corners only know that the block is sand, not which side this is.
            source = ShaderSource.patch(source, "driftSurface > 0.5", "driftSurface > 0.5 && surfaceNormal.y > 0.5");
            main = """
                        surfaceNormal = TfxFaceNormal();
                        vec3 side = abs(surfaceNormal);
                        tfxPlant = surfacePlant > 0.4 || (side.y < 0.05 && abs(side.x - side.z) < 0.05) ? 1.0 : 0.0;
                    #ifdef FOLIAGE_SSS
                        bool leaf = foliageSss > 0.85;
                    #else
                        bool leaf = false;
                    #endif
                        surfaceLighting = vec3(NaturalSunFacing(surfaceNormal, tfxPlant > 0.5, leaf),
                                               SurfaceDirectionalShade(surfaceNormal, lmcoord.y, tfxPlant > 0.5),
                                               NaturalSunReach(lmcoord.y, 1.0));
                    """;
        }
        source = ShaderSource.patch(source, "texture(gtexture, texcoord)", "TfxBlockTexture(gtexture, texcoord)");
        String fade = "";
        String after = "";
        if (TraceFX.CHUNK_FADE) {
            fade = ShaderSource.part("/tracefx/chunk_fade.fsh.glsl");
            main = "    float share = TfxChunkShare();\n" + main;
            // Water has a pass of its own later that knows no half water, so it comes in pixel by pixel.
            after = translucent ? "    if (share < TfxFadeThreshold()) discard;\n" : """
                        if (share < 0.999) {
                            // The haze of the air lies on all of the land, so the first bit comes in pixel by pixel too.
                            if (share < 0.25 * TfxFadeThreshold()) discard;
                            color.rgb = mix(texelFetch(tfxSky, ivec2(gl_FragCoord.xy), 0).rgb, color.rgb, share);
                            foliageMask.a = 112.0 / 255.0;
                        }
                    """;
        }
        return ShaderSource.VERSION + ShaderSource.renameMain(source) + fade + "\nvoid main() {\n" + main
                + "    tfx_traceMain();\n    color = TfxKeepUniforms(color);\n" + after + "}\n";
    }
}
