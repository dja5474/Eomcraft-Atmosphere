package dev.tracefx;

import static org.lwjgl.opengl.GL20C.glGetUniformLocation;
import static org.lwjgl.opengl.GL31C.*;
import static org.lwjgl.opengl.GL41C.glProgramUniform1i;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Fixed texture and image units. The game uses units 0 to 11, everything of ours sits above them. */
public final class Units {
    public static final int FIRST = 16;
    public static final Map<String, Integer> TEXTURES = new HashMap<>();
    public static final Map<String, Integer> IMAGES = new HashMap<>();

    static {
        List<String> names = List.of("colortex0", "colortex1", "colortex2", "colortex3", "colortex9", "colortex11",
                "colortex12", "colortex13", "colortex14", "colortex15", "depthtex0", "depthtex1", "shadowtex0",
                "shadowtex1", "shadowcolor0", "groundMapSampler", "airFroxelSampler", "shaftHistorySampler",
                "waterNoiseTexture", "atmosphereRamps", "dustPuffVolume", "dustDrift", "motesSheet", "moodRamps",
                "windStreaks", "cloudMap", "cloudDissolve", "animeCloudVolume", "animeCloudLayout", "waterPixel",
                "nightSky", "endNebula", "smaaAreaTex", "smaaSearchTex", "lightmap", "rcLightmap",
                "tfxVoxels", "tfxSections", "tfxAtlas", "tfxAtlasInfo", "tfxDepthA", "tfxRecordData", "tfxSky");
        for (int i = 0; i < names.size(); i++) {
            TEXTURES.put(names.get(i), FIRST + i);
        }
        IMAGES.put("colorimg9", 0);
        IMAGES.put("colorimg11", 1);
        IMAGES.put("colorimg13", 2);
        IMAGES.put("colorimg14", 3);
        IMAGES.put("colorimg15", 4);
        IMAGES.put("shaftHistoryImg", 5);
        IMAGES.put("airFroxelImg", 6);
        IMAGES.put("groundMapImg", 7);
    }

    private Units() {
    }

    /** GLSL 4.10 cannot name the units and the block's place in the shader itself, so each new program is told here. */
    public static void connect(int program) {
        if (!TraceFX.PLAIN || program <= 0) {
            return;
        }
        TEXTURES.forEach((name, unit) -> {
            int location = glGetUniformLocation(program, name);
            if (location >= 0) {
                glProgramUniform1i(program, location, unit);
            }
        });
        int block = glGetUniformBlockIndex(program, "TraceFxFrame");
        if (block != GL_INVALID_INDEX) {
            glUniformBlockBinding(program, block, FrameUniforms.BINDING);
        }
    }

    public static int texture(String name) {
        return TEXTURES.get(name);
    }
}
