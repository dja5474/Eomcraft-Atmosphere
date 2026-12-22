package dev.tracefx.gl;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL12C.*;
import static org.lwjgl.opengl.GL13C.*;
import static org.lwjgl.opengl.GL14C.*;
import static org.lwjgl.opengl.GL15C.*;
import static org.lwjgl.opengl.GL20C.*;
import static org.lwjgl.opengl.GL21C.*;
import static org.lwjgl.opengl.GL30C.*;
import static org.lwjgl.opengl.GL33C.*;

/**
 * Remembers the raw GL state before our passes and puts it back afterwards, so the caches of the game and of other
 * renderers stay correct.
 */
public final class GlState {
    /** The units the game uses. Ours start above and nobody else reads them. */
    private static final int UNITS = 16;

    private final int[] tex2d = new int[UNITS];
    private final int[] tex3d = new int[UNITS];
    private final int[] samplers = new int[UNITS];
    private final int[] viewport = new int[4];
    private final int[] colorMask = new int[4];
    private int program;
    private int activeUnit;
    private int depthFunc;
    private int drawFbo;
    private int readFbo;
    private int vao;
    private int unpackBuffer;
    private int[] unpack;
    private boolean blend;
    private boolean depthTest;
    private boolean cull;
    private boolean scissor;
    private boolean depthMask;
    private int[] blendFunc;
    private int blendEquation;

    public void save() {
        program = glGetInteger(GL_CURRENT_PROGRAM);
        activeUnit = glGetInteger(GL_ACTIVE_TEXTURE);
        drawFbo = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
        readFbo = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        vao = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        unpackBuffer = glGetInteger(GL_PIXEL_UNPACK_BUFFER_BINDING);
        unpack = new int[] {glGetInteger(GL_UNPACK_ROW_LENGTH), glGetInteger(GL_UNPACK_SKIP_ROWS),
            glGetInteger(GL_UNPACK_SKIP_PIXELS), glGetInteger(GL_UNPACK_ALIGNMENT),
            glGetInteger(GL_UNPACK_IMAGE_HEIGHT), glGetInteger(GL_UNPACK_SKIP_IMAGES)};
        depthFunc = glGetInteger(GL_DEPTH_FUNC);
        glGetIntegerv(GL_VIEWPORT, viewport);
        glGetIntegerv(GL_COLOR_WRITEMASK, colorMask);
        blend = glIsEnabled(GL_BLEND);
        depthTest = glIsEnabled(GL_DEPTH_TEST);
        cull = glIsEnabled(GL_CULL_FACE);
        scissor = glIsEnabled(GL_SCISSOR_TEST);
        depthMask = glGetBoolean(GL_DEPTH_WRITEMASK);
        blendFunc = new int[] {glGetInteger(GL_BLEND_SRC_RGB), glGetInteger(GL_BLEND_DST_RGB),
            glGetInteger(GL_BLEND_SRC_ALPHA), glGetInteger(GL_BLEND_DST_ALPHA)};
        blendEquation = glGetInteger(GL_BLEND_EQUATION_RGB);
        for (int i = 0; i < UNITS; i++) {
            glActiveTexture(GL_TEXTURE0 + i);
            tex2d[i] = glGetInteger(GL_TEXTURE_BINDING_2D);
            tex3d[i] = glGetInteger(GL_TEXTURE_BINDING_3D);
            samplers[i] = glGetInteger(GL_SAMPLER_BINDING);
            glBindSampler(i, 0);
        }
        glActiveTexture(GL_TEXTURE0);
        glBindBuffer(GL_PIXEL_UNPACK_BUFFER, 0);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
        glPixelStorei(GL_UNPACK_SKIP_ROWS, 0);
        glPixelStorei(GL_UNPACK_SKIP_PIXELS, 0);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        glPixelStorei(GL_UNPACK_IMAGE_HEIGHT, 0);
        glPixelStorei(GL_UNPACK_SKIP_IMAGES, 0);
        glDisable(GL_BLEND);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_CULL_FACE);
        glDisable(GL_SCISSOR_TEST);
        glDepthMask(false);
        glColorMask(true, true, true, true);
    }

    public void restore() {
        for (int i = 0; i < UNITS; i++) {
            glActiveTexture(GL_TEXTURE0 + i);
            glBindTexture(GL_TEXTURE_2D, tex2d[i]);
            glBindTexture(GL_TEXTURE_3D, tex3d[i]);
            glBindSampler(i, samplers[i]);
        }
        glActiveTexture(activeUnit);
        glUseProgram(program);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, drawFbo);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, readFbo);
        glBindVertexArray(vao);
        glBindBuffer(GL_PIXEL_UNPACK_BUFFER, unpackBuffer);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, unpack[0]);
        glPixelStorei(GL_UNPACK_SKIP_ROWS, unpack[1]);
        glPixelStorei(GL_UNPACK_SKIP_PIXELS, unpack[2]);
        glPixelStorei(GL_UNPACK_ALIGNMENT, unpack[3]);
        glPixelStorei(GL_UNPACK_IMAGE_HEIGHT, unpack[4]);
        glPixelStorei(GL_UNPACK_SKIP_IMAGES, unpack[5]);
        glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
        glColorMask(colorMask[0] != 0, colorMask[1] != 0, colorMask[2] != 0, colorMask[3] != 0);
        toggle(GL_BLEND, blend);
        toggle(GL_DEPTH_TEST, depthTest);
        toggle(GL_CULL_FACE, cull);
        toggle(GL_SCISSOR_TEST, scissor);
        glDepthMask(depthMask);
        glDepthFunc(depthFunc);
        glBlendFuncSeparate(blendFunc[0], blendFunc[1], blendFunc[2], blendFunc[3]);
        glBlendEquation(blendEquation);
    }

    private static void toggle(int cap, boolean on) {
        if (on) {
            glEnable(cap);
        } else {
            glDisable(cap);
        }
    }
}
