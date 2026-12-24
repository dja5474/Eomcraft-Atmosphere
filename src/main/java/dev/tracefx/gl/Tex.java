package dev.tracefx.gl;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL12C.*;
import static org.lwjgl.opengl.GL30C.*;

import java.nio.ByteBuffer;
import org.lwjgl.opengl.GL44C;

/** One texture. Callers restore the texture bindings, see {@link GlState}. */
public final class Tex {
    public final int id = glGenTextures();
    public final int target;
    public final int format;
    public final int width;
    public final int height;
    public final int depth;

    private Tex(int target, int format, int width, int height, int depth) {
        this.target = target;
        this.format = format;
        this.width = width;
        this.height = height;
        this.depth = depth;
    }

    public static Tex create2D(int format, int width, int height, boolean linear) {
        return create(GL_TEXTURE_2D, format, Math.max(width, 1), Math.max(height, 1), 1, linear, true, null);
    }

    public static Tex create3D(int format, int width, int height, int depth, boolean linear) {
        return create(GL_TEXTURE_3D, format, width, height, depth, linear, true, null);
    }

    public static Tex create(int target, int format, int width, int height, int depth, boolean linear, boolean clamp,
                             ByteBuffer pixels) {
        Tex tex = new Tex(target, format, width, height, depth);
        glBindTexture(target, tex.id);
        int transfer = transferFormat(format);
        int type = transferType(format);
        if (target == GL_TEXTURE_3D) {
            glTexImage3D(target, 0, format, width, height, depth, 0, transfer, type, pixels);
        } else {
            glTexImage2D(target, 0, format, width, height, 0, transfer, type, pixels);
        }
        int filter = linear ? GL_LINEAR : GL_NEAREST;
        int wrap = clamp ? GL_CLAMP_TO_EDGE : GL_REPEAT;
        glTexParameteri(target, GL_TEXTURE_MIN_FILTER, filter);
        glTexParameteri(target, GL_TEXTURE_MAG_FILTER, filter);
        glTexParameteri(target, GL_TEXTURE_WRAP_S, wrap);
        glTexParameteri(target, GL_TEXTURE_WRAP_T, wrap);
        glTexParameteri(target, GL_TEXTURE_WRAP_R, wrap);
        glTexParameteri(target, GL_TEXTURE_MAX_LEVEL, 0);
        return tex;
    }

    private static int transferFormat(int format) {
        return switch (format) {
            case GL_R32UI -> GL_RED_INTEGER;
            case GL_RG32UI -> GL_RG_INTEGER;
            case GL_R8, GL_R32F -> GL_RED;
            case GL_R8UI -> GL_RED_INTEGER;
            case GL_RGBA16UI, GL_RGBA32UI -> GL_RGBA_INTEGER;
            case GL_RG16F, GL_RG32F -> GL_RG;
            case GL_R11F_G11F_B10F -> GL_RGB;
            case GL_DEPTH_COMPONENT32F -> GL_DEPTH_COMPONENT;
            default -> GL_RGBA;
        };
    }

    private static int transferType(int format) {
        return switch (format) {
            case GL_R32UI, GL_RG32UI, GL_RGBA32UI -> GL_UNSIGNED_INT;
            case GL_RGBA16UI -> GL_UNSIGNED_SHORT;
            case GL_DEPTH_COMPONENT32F, GL_R32F, GL_RGBA16F, GL_RG16F, GL_RG32F, GL_R11F_G11F_B10F -> GL_FLOAT;
            default -> GL_UNSIGNED_BYTE;
        };
    }

    public void enableMips() {
        glBindTexture(target, id);
        glTexParameteri(target, GL_TEXTURE_MAX_LEVEL, 1000);
        glTexParameteri(target, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
        glGenerateMipmap(target);
    }

    /** Fills a texture with zeros. */
    public void clear() {
        if (org.lwjgl.opengl.GL.getCapabilities().OpenGL44) {
            GL44C.glClearTexImage(id, 0, transferFormat(format), transferType(format), (ByteBuffer) null);
        } else {
            int size = width * height * depth * 16;
            ByteBuffer zeros = org.lwjgl.system.MemoryUtil.memCalloc(size);
            glBindTexture(target, id);
            if (target == GL_TEXTURE_3D) {
                glTexSubImage3D(target, 0, 0, 0, 0, width, height, depth, transferFormat(format), transferType(format), zeros);
            } else {
                glTexSubImage2D(target, 0, 0, 0, width, height, transferFormat(format), transferType(format), zeros);
            }
            org.lwjgl.system.MemoryUtil.memFree(zeros);
        }
    }

    public void delete() {
        glDeleteTextures(id);
    }
}
