package dev.tracefx;

import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.VertexFormat;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.ShaderInstance;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.server.packs.resources.Resource;
import net.minecraft.server.packs.resources.ResourceProvider;

/**
 * Trace's versions of the game's world shaders. While the world is drawn, {@link #replace} hands them out in place of
 * the originals, which stay untouched for the inventory and for other mods.
 */
public final class TraceShaders {
    private static final String ENTITY = "#define TFX_ENTITY\n#define TFX_LIGHT\n#define TFX_NORMAL\n";
    private static final String CHUNK = "#define TFX_CHUNK\n#define TFX_LIGHT\n#define TFX_NORMAL\n";
    private static int generation;

    private final boolean end;
    private final Map<String, TraceShader> world = new HashMap<>();
    private final Map<String, TraceShader> hand = new HashMap<>();
    private final Map<String, TraceShader> shadow = new HashMap<>();
    private final Map<String, TraceShader> sky = new HashMap<>();
    private final List<TraceShader> all = new ArrayList<>();

    public TraceShaders(boolean end) {
        this.end = end;
        generation++;
        try {
            build();
        } catch (IOException | RuntimeException e) {
            delete();
            throw new IllegalStateException(e.getMessage(), e);
        }
    }

    private void build() throws IOException {
        chunk("rendertype_solid", "#define TERRAIN_SOLID\n");
        chunk("rendertype_cutout_mipped", "#define alphaTestRef 0.5\n");
        chunk("rendertype_cutout", "#define alphaTestRef 0.1\n");
        for (String name : List.of("rendertype_translucent", "rendertype_translucent_moving_block", "rendertype_tripwire")) {
            // Tripwire is mostly transparent, and would vanish with a higher limit.
            String defines = CHUNK + "#define alphaTestRef " + (name.endsWith("tripwire") ? "0.1" : "0.004") + "\n";
            world.put(name, load(name, DefaultVertexFormat.BLOCK, 4,
                    vertex("/program/gbuffers/water.vsh.glsl", defines), fragment("/program/gbuffers/water.fsh.glsl", defines)));
        }

        for (String name : List.of("solid", "cutout", "cutout_no_cull", "cutout_no_cull_z_offset", "smooth_cutout",
                "no_outline", "decal")) {
            entity("rendertype_entity_" + name, "entities", !name.equals("no_outline"),
                    name.equals("solid") ? "0.0" : "0.1", "");
        }
        entity("rendertype_armor_cutout_no_cull", "entities", false, "0.1", "");
        entity("rendertype_entity_translucent", "entities_translucent", true, "0.1", "");
        entity("rendertype_entity_translucent_cull", "entities_translucent", false, "0.1", "");
        entity("rendertype_item_entity_translucent_cull", "entities_translucent", false, "0.1", "");
        entity("rendertype_entity_translucent_emissive", "entities_translucent", true, "0.1", "#define TFX_FULL_BRIGHT\n");

        String text = "#define TFX_ENTITY\n#define TFX_LIGHT\n#define alphaTestRef 0.1\n";
        String textFragment = ShaderSource.patch(entityFragment("entities_translucent", text),
                "bool text = textureSize(gtexture, 0) == ivec2(256) || all(lessThan(glcolor.rgb, vec3(0.002)));", "bool text = true;");
        world.put("rendertype_text", load("rendertype_text", DefaultVertexFormat.POSITION_COLOR_TEX_LIGHTMAP, 2,
                vertex("/program/gbuffers/entities_translucent.vsh.glsl", text), textFragment));

        String particle = "#define TFX_LIGHT\n#define alphaTestRef 0.1\n";
        world.put("particle", load("particle", DefaultVertexFormat.PARTICLE, 2,
                vertex("/program/gbuffers/particles.vsh.glsl", particle), fragment("/program/gbuffers/particles.fsh.glsl", particle)));

        String plain = "#define TFX_LIGHT\n#define alphaTestRef 0.004\n";
        world.put("rendertype_beacon_beam", load("rendertype_beacon_beam", DefaultVertexFormat.BLOCK, 2,
                vertex("/program/gbuffers/textured.vsh.glsl", plain), fragment("/program/gbuffers/beacon_beam.fsh.glsl", plain)));
        world.put("rendertype_eyes", load("rendertype_eyes", DefaultVertexFormat.NEW_ENTITY, 1,
                vertex("/program/gbuffers/textured.vsh.glsl", plain), fragment("/program/gbuffers/spidereyes.fsh.glsl", plain)));
        String untextured = "#define TFX_NO_TEXTURE\n";
        world.put("rendertype_lightning", load("rendertype_lightning", DefaultVertexFormat.POSITION_COLOR, 2,
                vertex("/program/gbuffers/textured.vsh.glsl", untextured), fragment("/tracefx/effect.fsh.glsl", untextured)));

        String skyVertex = "#define TFX_SKY\nuniform int renderStage;\n";
        sky.put("position_tex_color", load("position_tex_color", DefaultVertexFormat.POSITION_TEX_COLOR, 1,
                vertex("/program/gbuffers/sky_textured.vsh.glsl", skyVertex), fragment("/program/gbuffers/sky_textured.fsh.glsl", skyVertex)));

        if (Options.on("SHADOWS")) {
            TraceShader entities = shadow("shadow_entity", DefaultVertexFormat.NEW_ENTITY);
            TraceShader blocks = shadow("shadow_block", DefaultVertexFormat.BLOCK);
            for (String name : world.keySet()) {
                if (name.startsWith("rendertype_entity_") || name.startsWith("rendertype_armor") || name.startsWith("rendertype_item")) {
                    shadow.put(name, entities);
                }
            }
            for (String name : List.of("rendertype_solid", "rendertype_cutout", "rendertype_cutout_mipped")) {
                shadow.put(name, blocks);
            }
        }
    }

    private TraceShader shadow(String name, VertexFormat format) throws IOException {
        return load(name, format, 1, ShaderSource.program("/tracefx/shadow_entity.vsh.glsl", end, ""),
                ShaderSource.program("/tracefx/shadow_entity.fsh.glsl", end, ""));
    }

    private void chunk(String name, String defines) throws IOException {
        String all = CHUNK + defines;
        world.put(name, load(name, DefaultVertexFormat.BLOCK, 2, vertex("/program/gbuffers/terrain.vsh.glsl", all),
                fragment("/program/gbuffers/terrain.fsh.glsl", all)));
    }

    private void entity(String name, String file, boolean overlay, String alpha, String extra) throws IOException {
        String defines = ENTITY + (overlay ? "#define TFX_OVERLAY\n" : "") + "#define alphaTestRef " + alpha + "\n" + extra;
        world.put(name, load(name, DefaultVertexFormat.NEW_ENTITY, 2,
                vertex("/program/gbuffers/" + file + ".vsh.glsl", defines), entityFragment(file, defines)));
        String held = defines + "#define HAND_PASS\n";
        hand.put(name, load(name + "_hand", DefaultVertexFormat.NEW_ENTITY, 1,
                vertex("/program/gbuffers/entities_translucent.vsh.glsl", held),
                fragment("/program/gbuffers/entities_translucent.fsh.glsl", held)));
    }

    private String entityFragment(String file, String defines) {
        String source = fragment("/program/gbuffers/" + file + ".fsh.glsl",
                defines + "uniform int tfxBlockEntities;\nflat in vec4 entityColor;\n");
        // Trace has separate files for chests, signs and the like that only differ in these two places.
        source = ShaderSource.patch(source, "112.0 / 255.0 : 0.45;", "112.0 / 255.0 : (tfxBlockEntities != 0 ? 0.5 : 0.45);");
        return ShaderSource.patch(source, "NaturalEntityFacing(worldNormal) : 0.0;",
                "(tfxBlockEntities != 0 ? NaturalSunFacing(worldNormal, isPlant, false) : NaturalEntityFacing(worldNormal)) : 0.0;");
    }

    private String vertex(String path, String defines) {
        String source = ShaderSource.VERSION + ShaderSource.body(path, end, defines + "const int entityId = 0;\n",
                "/tracefx/vanilla.vsh.glsl");
        return ShaderSource.renameMain(source);
    }

    private String fragment(String path, String defines) {
        return ShaderSource.program(path, end, defines + "#define gtexture Sampler0\nuniform int currentRenderedItemId;\n");
    }

    private TraceShader load(String name, VertexFormat format, int outputs, String vertex, String fragment) throws IOException {
        String unique = name + "_" + generation;
        StringBuilder json = new StringBuilder("{\"vertex\":\"" + TraceFX.ID + ":" + unique + "\",\"fragment\":\"" + TraceFX.ID + ":" + unique + "\",\"samplers\":[");
        if (!vertex.contains("#define TFX_NO_TEXTURE")) {
            json.append("{\"name\":\"Sampler0\"}");
        }
        if (vertex.contains("#define TFX_OVERLAY") && !vertex.contains("#define HAND_PASS")) {
            json.append(",{\"name\":\"Sampler1\"}");
        }
        // This version of the game only gives the vertex format its places when the names are listed here.
        json.append("],\"attributes\":[\"").append(String.join("\",\"", format.getElementAttributeNames())).append("\"],\"uniforms\":[");
        boolean first = true;
        if (vertex.contains("uniform mat4 ModelViewMat;")) {
            for (String matrix : List.of("ModelViewMat", "ProjMat")) {
                json.append(first ? "" : ",").append("{\"name\":\"").append(matrix)
                        .append("\",\"type\":\"matrix4x4\",\"count\":16,\"values\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]}");
                first = false;
            }
            json.append(",{\"name\":\"ColorModulator\",\"type\":\"float\",\"count\":4,\"values\":[1,1,1,1]}");
            json.append(",{\"name\":\"ChunkOffset\",\"type\":\"float\",\"count\":3,\"values\":[0,0,0]}");
        }
        json.append("]}");
        Map<String, String> files = Map.of("shaders/core/" + unique + ".json", json.toString(),
                "shaders/core/" + unique + ".vsh", vertex, "shaders/core/" + unique + ".fsh", fragment);
        ResourceProvider provider = location -> {
            String text = files.get(location.getPath());
            return text == null ? Optional.empty() : Optional.of(new Resource(Minecraft.getInstance().getVanillaPackResources(),
                    () -> new ByteArrayInputStream(text.getBytes(StandardCharsets.UTF_8))));
        };
        TraceFX.dump(unique + ".vsh", vertex);
        TraceFX.dump(unique + ".fsh", fragment);
        TraceShader shader;
        try {
            shader = new TraceShader(provider, new ResourceLocation(TraceFX.ID, unique), format, outputs);
        } catch (IOException e) {
            if (TraceFX.collect(e)) {
                return null;
            }
            throw e;
        }
        TraceFX.check(unique, shader.getId());
        all.add(shader);
        return shader;
    }

    /** For the sun and the moon. */
    public ShaderInstance sky() {
        return sky.get("position_tex_color");
    }

    /** The shader to draw with instead of the given one, or null to keep it. */
    public ShaderInstance replace(ShaderInstance original, Phase phase) {
        return switch (phase) {
            case WORLD, BLOCK_ENTITIES, TRANSLUCENT -> world.get(original.getName());
            case HAND -> hand.get(original.getName());
            case SHADOW -> shadow.get(original.getName());
            case SKY -> end ? sky.get(original.getName()) : null;
            default -> null;
        };
    }

    public void delete() {
        all.forEach(ShaderInstance::close);
        all.clear();
    }
}
