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

import com.mojang.blaze3d.platform.GlStateManager;
import dev.tracefx.IrisCompat;
import dev.tracefx.TraceFX;
import net.neoforged.neoforge.client.GlStateBackup;

/**
 * Remembers the raw GL state before our passes and puts it back afterwards, so the caches of the game and of other
 * renderers stay correct. Asking the driver is slow, so what the game keeps track of itself is taken from there, and
 * the texture units are only looked at by those who use them, see {@link #units()}.
 */
public final class GlState {
    /** How many of the game's units ours use, from 0. All other textures of ours sit above the game's. */
    private static final int UNITS = 2;

    private final int[] tex2d = new int[UNITS];
    private final int[] samplers = new int[UNITS];
    private final int[] viewport = new int[4];
    private final int[] unpack = new int[6];
    private final GlStateBackup game = new GlStateBackup();
    private int tex3d;
    private int program;
    private int activeUnit;
    private int drawFbo;
    private int readFbo;
    private int vao;
    private int unpackBuffer;
    private boolean unitsSaved;

    public void save() {
        unitsSaved = false;
        program = glGetInteger(GL_CURRENT_PROGRAM);
        drawFbo = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
        readFbo = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        vao = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        glGetIntegerv(GL_VIEWPORT, viewport);
        if (IrisCompat.packInUse()) {
            // Iris holds some of the game's calls back while its shaders draw.
            ask(game);
            activeUnit = glGetInteger(GL_ACTIVE_TEXTURE);
        } else {
            GlStateManager._backupGlState(game);
            activeUnit = GlStateManager._getActiveTexture();
            if (TraceFX.DUMP) {
                compare();
            }
        }
        glActiveTexture(GL_TEXTURE0);
        glDisable(GL_BLEND);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_CULL_FACE);
        glDisable(GL_SCISSOR_TEST);
        glDepthMask(false);
        glColorMask(true, true, true, true);
    }

    /** Before textures are bound to the game's first units or filled from memory. Only the first call after save() counts. */
    public void units() {
        if (unitsSaved) {
            return;
        }
        unitsSaved = true;
        tex3d = glGetInteger(GL_TEXTURE_BINDING_3D);
        for (int i = UNITS - 1; i >= 0; i--) {
            glActiveTexture(GL_TEXTURE0 + i);
            tex2d[i] = glGetInteger(GL_TEXTURE_BINDING_2D);
            samplers[i] = glGetInteger(GL_SAMPLER_BINDING);
            glBindSampler(i, 0);
        }
        unpackBuffer = glGetInteger(GL_PIXEL_UNPACK_BUFFER_BINDING);
        unpack[0] = glGetInteger(GL_UNPACK_ROW_LENGTH);
        unpack[1] = glGetInteger(GL_UNPACK_SKIP_ROWS);
        unpack[2] = glGetInteger(GL_UNPACK_SKIP_PIXELS);
        unpack[3] = glGetInteger(GL_UNPACK_ALIGNMENT);
        unpack[4] = glGetInteger(GL_UNPACK_IMAGE_HEIGHT);
        unpack[5] = glGetInteger(GL_UNPACK_SKIP_IMAGES);
        glBindBuffer(GL_PIXEL_UNPACK_BUFFER, 0);
        unpack(0, 0, 0, 1, 0, 0);
    }

    public void restore() {
        if (unitsSaved) {
            unitsSaved = false;
            for (int i = 0; i < UNITS; i++) {
                glActiveTexture(GL_TEXTURE0 + i);
                glBindTexture(GL_TEXTURE_2D, tex2d[i]);
                glBindSampler(i, samplers[i]);
            }
            glActiveTexture(GL_TEXTURE0);
            glBindTexture(GL_TEXTURE_3D, tex3d);
            glBindBuffer(GL_PIXEL_UNPACK_BUFFER, unpackBuffer);
            unpack(unpack[0], unpack[1], unpack[2], unpack[3], unpack[4], unpack[5]);
        }
        glActiveTexture(activeUnit);
        glUseProgram(program);
        glBindVertexArray(vao);
        restoreTarget();
        glColorMask(game.colorMaskRed, game.colorMaskGreen, game.colorMaskBlue, game.colorMaskAlpha);
        toggle(GL_BLEND, game.blendEnabled);
        toggle(GL_DEPTH_TEST, game.depthEnabled);
        toggle(GL_CULL_FACE, game.cullEnabled);
        toggle(GL_SCISSOR_TEST, game.scissorEnabled);
        glDepthMask(game.depthMask);
        glDepthFunc(game.depthFunc);
        glBlendFuncSeparate(game.blendSrcRgb, game.blendDestRgb, game.blendSrcAlpha, game.blendDestAlpha);
    }

    /** Back to the framebuffers and the viewport of the last save(). */
    public void restoreTarget() {
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, drawFbo);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, readFbo);
        glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
    }

    /** The framebuffer that was drawn into at the last save(). */
    public int drawFbo() {
        return drawFbo;
    }

    private static void ask(GlStateBackup out) {
        int[] mask = new int[4];
        glGetIntegerv(GL_COLOR_WRITEMASK, mask);
        out.colorMaskRed = mask[0] != 0;
        out.colorMaskGreen = mask[1] != 0;
        out.colorMaskBlue = mask[2] != 0;
        out.colorMaskAlpha = mask[3] != 0;
        out.blendEnabled = glIsEnabled(GL_BLEND);
        out.depthEnabled = glIsEnabled(GL_DEPTH_TEST);
        out.cullEnabled = glIsEnabled(GL_CULL_FACE);
        out.scissorEnabled = glIsEnabled(GL_SCISSOR_TEST);
        out.depthMask = glGetBoolean(GL_DEPTH_WRITEMASK);
        out.depthFunc = glGetInteger(GL_DEPTH_FUNC);
        out.blendSrcRgb = glGetInteger(GL_BLEND_SRC_RGB);
        out.blendDestRgb = glGetInteger(GL_BLEND_DST_RGB);
        out.blendSrcAlpha = glGetInteger(GL_BLEND_SRC_ALPHA);
        out.blendDestAlpha = glGetInteger(GL_BLEND_DST_ALPHA);
    }

    /** Development only: is what the game believes also what the driver says? */
    private void compare() {
        GlStateBackup real = new GlStateBackup();
        ask(real);
        String believed = describe(game, activeUnit);
        String actual = describe(real, glGetInteger(GL_ACTIVE_TEXTURE));
        if (!believed.equals(actual)) {
            TraceFX.LOG.error("GLSTATE game {} driver {}", believed, actual, new Throwable());
        }
    }

    private static String describe(GlStateBackup s, int unit) {
        return "mask " + s.colorMaskRed + s.colorMaskGreen + s.colorMaskBlue + s.colorMaskAlpha + " blend " + s.blendEnabled + " "
                + s.blendSrcRgb + " " + s.blendDestRgb + " " + s.blendSrcAlpha + " " + s.blendDestAlpha + " depth " + s.depthEnabled
                + s.depthMask + s.depthFunc + " cull " + s.cullEnabled + " scissor " + s.scissorEnabled + " unit " + unit;
    }

    private static void unpack(int row, int skipRows, int skipPixels, int alignment, int height, int skipImages) {
        glPixelStorei(GL_UNPACK_ROW_LENGTH, row);
        glPixelStorei(GL_UNPACK_SKIP_ROWS, skipRows);
        glPixelStorei(GL_UNPACK_SKIP_PIXELS, skipPixels);
        glPixelStorei(GL_UNPACK_ALIGNMENT, alignment);
        glPixelStorei(GL_UNPACK_IMAGE_HEIGHT, height);
        glPixelStorei(GL_UNPACK_SKIP_IMAGES, skipImages);
    }

    private static void toggle(int cap, boolean on) {
        if (on) {
            glEnable(cap);
        } else {
            glDisable(cap);
        }
    }
}
