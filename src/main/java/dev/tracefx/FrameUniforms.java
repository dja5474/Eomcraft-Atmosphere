package dev.tracefx;

import static org.lwjgl.opengl.GL15C.*;
import static org.lwjgl.opengl.GL30C.glBindBufferBase;
import static org.lwjgl.opengl.GL31C.GL_UNIFORM_BUFFER;

import java.nio.ByteBuffer;
import java.util.LinkedHashMap;
import java.util.Map;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.joml.Vector3fc;
import org.lwjgl.system.MemoryUtil;

/** One std140 uniform block with every plain uniform that Trace reads. All programs share it. */
public final class FrameUniforms {
    public static final int BINDING = 11;
    private static final String[] FIELDS = """
            mat4 gbufferModelView
            mat4 gbufferModelViewInverse
            mat4 gbufferProjection
            mat4 gbufferProjectionInverse
            mat4 gbufferPreviousModelView
            mat4 gbufferPreviousProjection
            mat4 shadowModelView
            mat4 shadowModelViewInverse
            mat4 shadowProjection
            mat4 shadowProjectionInverse
            mat4 tfxBob
            mat4 tfxBobInverse
            vec3 cameraPosition
            vec3 previousCameraPosition
            vec3 eyePosition
            vec3 relativeEyePosition
            vec3 sunPosition
            vec3 moonPosition
            vec3 shadowLightPosition
            vec3 upPosition
            vec3 fogColor
            vec3 skyColor
            vec3 naturalSunTint
            vec3 naturalSkyTint
            vec3 naturalCaveTint
            vec3 foliageSssTint
            vec3 sunPathDirection
            vec3 sunPathIrisDir
            vec3 airBiomeTint
            vec2 resolution
            vec2 resolutionInv
            ivec2 eyeBrightness
            ivec2 eyeBrightnessSmooth
            ivec3 tfxGridMin
            ivec3 tfxCameraBlock
            vec3 tfxCameraFract
            float naturalSunStrength
            float airClimateWarm
            float airClimateCold
            float airClimateHumid
            float airBiomeSwamp
            float airBiomeCherry
            float airBiomeRiver
            float airBiomeJungle
            float airBiomeBadlands
            float airBiomeFlower
            float airBiomeDark
            float blizzardAmount
            float cloudRainTrail
            float stormFloor
            float mistFloor
            float flickerTime
            float skyWeatherShown
            float tfxWhiteout
            float dustStormCycle
            float sandstormCycle
            float stormAmount
            float darknessFactor
            float darknessLightFactor
            float nightVision
            float screenBrightness
            float rainStrength
            float thunderStrength
            float wetness
            float sunAngle
            float frameTimeCounter
            float viewWidth
            float viewHeight
            float near
            float far
            float fogStart
            float fogEnd
            float livingWindActive
            float livingWindStrength
            float livingWindDirectionX
            float livingWindDirectionZ
            float livingWindAmplitude
            float livingWindTime
            float livingWindStormOffsetX
            float livingWindStormOffsetZ
            int isEyeInWater
            int worldDay
            int worldTime
            int moonPhase
            int frameCounter
            bool hasSkylight
            bool hasCeiling
            bool overworldSky
            bool isRightHanded
            """.trim().split("\n");
    private static final Map<String, Integer> OFFSETS = new LinkedHashMap<>();
    private static final int SIZE;
    /** What the graphics card has got. */
    private static final ByteBuffer UPLOADED;
    private static boolean known;
    private static final ByteBuffer DATA;
    private static final float[] MATRIX = new float[16];
    private static int buffer;

    static {
        int offset = 0;
        for (String field : FIELDS) {
            String[] parts = field.trim().split(" ");
            int align = switch (parts[0]) {
                case "mat4", "vec3", "ivec3" -> 16;
                case "vec2", "ivec2" -> 8;
                default -> 4;
            };
            int size = switch (parts[0]) {
                case "mat4" -> 64;
                case "vec3", "ivec3" -> 12;
                case "vec2", "ivec2" -> 8;
                default -> 4;
            };
            offset = (offset + align - 1) / align * align;
            OFFSETS.put(parts[1], offset);
            offset += size;
        }
        SIZE = (offset + 15) / 16 * 16;
        DATA = MemoryUtil.memCalloc(SIZE);
        UPLOADED = MemoryUtil.memCalloc(SIZE);
    }

    private FrameUniforms() {
    }

    static String block(boolean end) {
        StringBuilder out = new StringBuilder((TraceFX.PLAIN ? "layout(std140)" : "layout(std140, binding = " + BINDING + ")") + " uniform TraceFxFrame {\n");
        for (String field : FIELDS) {
            String name = field.trim();
            // Trace declares these two as constants in the End.
            if (end && (name.endsWith(" naturalSunStrength") || name.endsWith(" naturalCaveTint"))) {
                name += "Unused";
            }
            out.append("    ").append(name).append(";\n");
        }
        return out.append("};\n").toString();
    }

    private static int at(String name) {
        Integer offset = OFFSETS.get(name);
        if (offset == null) {
            throw new IllegalArgumentException("Unknown uniform " + name);
        }
        return offset;
    }

    public static void set(String name, float value) {
        DATA.putFloat(at(name), value);
    }

    static int integer(String name, int part) {
        return DATA.getInt(at(name) + part * 4);
    }

    static int integer(String name) {
        return DATA.getInt(at(name));
    }

    public static float get(String name) {
        return DATA.getFloat(at(name));
    }

    public static void set(String name, int value) {
        DATA.putInt(at(name), value);
    }

    public static void set(String name, boolean value) {
        DATA.putInt(at(name), value ? 1 : 0);
    }

    public static void set(String name, float x, float y) {
        int o = at(name);
        DATA.putFloat(o, x).putFloat(o + 4, y);
    }

    public static void set(String name, int x, int y) {
        int o = at(name);
        DATA.putInt(o, x).putInt(o + 4, y);
    }

    public static void set(String name, float x, float y, float z) {
        int o = at(name);
        DATA.putFloat(o, x).putFloat(o + 4, y).putFloat(o + 8, z);
    }

    public static void set(String name, int x, int y, int z) {
        int o = at(name);
        DATA.putInt(o, x).putInt(o + 4, y).putInt(o + 8, z);
    }

    public static void set(String name, Vector3fc v) {
        set(name, v.x(), v.y(), v.z());
    }

    public static Vector3f vector(String name) {
        int o = at(name);
        return new Vector3f(DATA.getFloat(o), DATA.getFloat(o + 4), DATA.getFloat(o + 8));
    }

    public static void set(String name, Matrix4f m) {
        int o = at(name);
        m.get(MATRIX);
        for (int i = 0; i < 16; i++) {
            DATA.putFloat(o + i * 4, MATRIX[i]);
        }
    }

    public static Matrix4f matrix(String name) {
        int o = at(name);
        for (int i = 0; i < 16; i++) {
            MATRIX[i] = DATA.getFloat(o + i * 4);
        }
        return new Matrix4f().set(MATRIX);
    }

    /** Development only: all values as text. */
    static String describe() {
        StringBuilder out = new StringBuilder();
        for (String field : FIELDS) {
            String[] parts = field.trim().split(" ");
            int count = parts[0].equals("mat4") ? 16 : Character.isDigit(parts[0].charAt(parts[0].length() - 1))
                    ? parts[0].charAt(parts[0].length() - 1) - '0' : 1;
            out.append(parts[1]).append(" =");
            for (int i = 0; i < count; i++) {
                int at = at(parts[1]) + i * 4;
                out.append(' ').append(parts[0].startsWith("i") || parts[0].equals("bool") ? String.valueOf(DATA.getInt(at)) : String.valueOf(DATA.getFloat(at)));
            }
            out.append('\n');
        }
        return out.toString();
    }

    /** Before the first upload of a frame: whatever the buffer holds, it is filled and bound again. */
    static void forget() {
        known = false;
    }

    /** Nobody relies on the plain uniform buffer binding, everyone binds before use. */
    public static void upload() {
        if (known && DATA.equals(UPLOADED)) {
            return;
        }
        known = true;
        MemoryUtil.memCopy(DATA, UPLOADED);
        if (buffer == 0) {
            buffer = glGenBuffers();
            glBindBuffer(GL_UNIFORM_BUFFER, buffer);
            glBufferData(GL_UNIFORM_BUFFER, SIZE, GL_STREAM_DRAW);
        }
        glBindBuffer(GL_UNIFORM_BUFFER, buffer);
        glBufferData(GL_UNIFORM_BUFFER, DATA, GL_STREAM_DRAW);
        glBindBufferBase(GL_UNIFORM_BUFFER, BINDING, buffer);
        glBindBuffer(GL_UNIFORM_BUFFER, 0);
    }
}
