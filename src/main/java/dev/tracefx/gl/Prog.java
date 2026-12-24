package dev.tracefx.gl;

import static org.lwjgl.opengl.GL20C.*;
import static org.lwjgl.opengl.GL42C.*;
import static org.lwjgl.opengl.GL43C.*;

import dev.tracefx.TraceFX;
import dev.tracefx.Units;
import it.unimi.dsi.fastutil.objects.Object2IntOpenHashMap;
import org.joml.Matrix4f;

/** A linked program. Textures sit on fixed units and most values in the shared block, so only a few uniforms are left. */
public final class Prog {
    private final int id;
    private final float[] matrix = new float[16];
    /** Asking the driver for these each time is slow. */
    private final Object2IntOpenHashMap<String> locations = new Object2IntOpenHashMap<>();

    private Prog(int id) {
        this.id = id;
    }

    public static Prog draw(String name, String vertex, String fragment) {
        TraceFX.dump(name + ".vsh", vertex);
        TraceFX.dump(name + ".fsh", fragment);
        try {
            return link(name, compile(name, GL_VERTEX_SHADER, vertex), compile(name, GL_FRAGMENT_SHADER, fragment));
        } catch (IllegalStateException e) {
            if (TraceFX.collect(e)) {
                return new Prog(0);
            }
            throw e;
        }
    }

    public static Prog compute(String name, String source) {
        TraceFX.dump(name + ".csh", source);
        try {
            return link(name, compile(name, GL_COMPUTE_SHADER, source));
        } catch (IllegalStateException e) {
            if (TraceFX.collect(e)) {
                return new Prog(0);
            }
            throw e;
        }
    }

    private static int compile(String name, int type, String source) {
        int shader = glCreateShader(type);
        glShaderSource(shader, source);
        glCompileShader(shader);
        if (glGetShaderi(shader, GL_COMPILE_STATUS) == 0) {
            String log = glGetShaderInfoLog(shader);
            glDeleteShader(shader);
            throw new IllegalStateException("Shader " + name + " does not compile:\n" + log);
        }
        return shader;
    }

    private static Prog link(String name, int... shaders) {
        int id = glCreateProgram();
        for (int shader : shaders) {
            glAttachShader(id, shader);
        }
        glLinkProgram(id);
        for (int shader : shaders) {
            glDeleteShader(shader);
        }
        if (glGetProgrami(id, GL_LINK_STATUS) == 0) {
            String log = glGetProgramInfoLog(id);
            glDeleteProgram(id);
            throw new IllegalStateException("Shader " + name + " does not link:\n" + log);
        }
        Units.connect(id);
        TraceFX.check(name, id);
        return new Prog(id);
    }

    private int at(String uniform) {
        int location = locations.getOrDefault(uniform, -2);
        if (location == -2) {
            location = glGetUniformLocation(id, uniform);
            locations.put(uniform, location);
        }
        return location;
    }

    public void use() {
        glUseProgram(id);
    }

    public void set(String uniform, int value) {
        glUniform1i(at(uniform), value);
    }

    public void set(String uniform, int x, int y, int z) {
        glUniform3i(at(uniform), x, y, z);
    }

    public void set(String uniform, float value) {
        glUniform1f(at(uniform), value);
    }

    public void set(String uniform, float x, float y) {
        glUniform2f(at(uniform), x, y);
    }

    public void set(String uniform, float x, float y, float z) {
        glUniform3f(at(uniform), x, y, z);
    }

    public void set(String uniform, float x, float y, float z, float w) {
        glUniform4f(at(uniform), x, y, z, w);
    }

    public void set(String uniform, Matrix4f value) {
        glUniformMatrix4fv(at(uniform), false, value.get(matrix));
    }

    /** Runs a compute shader and makes its writes visible to everything after it. */
    public void dispatch(int x, int y, int z) {
        glUseProgram(id);
        glDispatchCompute(x, y, z);
        glMemoryBarrier(GL_SHADER_IMAGE_ACCESS_BARRIER_BIT | GL_TEXTURE_FETCH_BARRIER_BIT | GL_FRAMEBUFFER_BARRIER_BIT);
    }

    public void delete() {
        glDeleteProgram(id);
    }
}
