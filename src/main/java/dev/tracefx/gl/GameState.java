package dev.tracefx.gl;

import com.mojang.blaze3d.platform.GlStateManager;

/** The part of OpenGL's state that the game keeps track of itself. */
final class GameState {
    boolean blendEnabled;
    int blendSrcRgb;
    int blendDestRgb;
    int blendSrcAlpha;
    int blendDestAlpha;
    boolean depthEnabled;
    boolean depthMask;
    int depthFunc;
    boolean cullEnabled;
    boolean scissorEnabled;
    boolean colorMaskRed;
    boolean colorMaskGreen;
    boolean colorMaskBlue;
    boolean colorMaskAlpha;

    /** What the game believes, without asking the driver. */
    void read() {
        blendEnabled = GlStateManager.BLEND.mode.enabled;
        blendSrcRgb = GlStateManager.BLEND.srcRgb;
        blendDestRgb = GlStateManager.BLEND.dstRgb;
        blendSrcAlpha = GlStateManager.BLEND.srcAlpha;
        blendDestAlpha = GlStateManager.BLEND.dstAlpha;
        depthEnabled = GlStateManager.DEPTH.mode.enabled;
        depthMask = GlStateManager.DEPTH.mask;
        depthFunc = GlStateManager.DEPTH.func;
        cullEnabled = GlStateManager.CULL.enable.enabled;
        scissorEnabled = GlStateManager.SCISSOR.mode.enabled;
        colorMaskRed = GlStateManager.COLOR_MASK.red;
        colorMaskGreen = GlStateManager.COLOR_MASK.green;
        colorMaskBlue = GlStateManager.COLOR_MASK.blue;
        colorMaskAlpha = GlStateManager.COLOR_MASK.alpha;
    }
}
