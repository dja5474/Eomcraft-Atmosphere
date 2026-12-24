package dev.tracefx;

import static org.lwjgl.opengl.GL11C.*;
import static org.lwjgl.opengl.GL30C.*;

import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.blaze3d.vertex.VertexSorting;
import dev.tracefx.gl.GlState;
import dev.tracefx.gl.Prog;
import dev.tracefx.gl.Tex;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.Camera;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.LightTexture;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.entity.EntityRenderDispatcher;
import net.minecraft.util.Mth;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.phys.Vec3;
import org.joml.Matrix4f;
import org.joml.Matrix4fStack;
import org.joml.Vector3d;

/**
 * The sun's depth map. The blocks come from rays through {@link VoxelGrid}, spread over a few frames and only when
 * something changed. Players and other entities are drawn into a copy of it every frame, when there are any.
 */
public final class ShadowMap {
    private static final int STRIPS = 4;
    private static final double SNAP = 8.0;
    /** Trace draws entities into its shadow map up to 32 blocks away, whatever the shadow distance. */
    private static final double ENTITY_REACH = 32.0;
    /** Turn of the sun that makes a new map worthwhile, in turns: a twentieth of a degree. */
    private static final float ANGLE_STEP = 0.05f / 360.0f;

    /** Everything a finished map depends on. */
    private static final class State {
        final Vector3d anchor = new Vector3d();
        float angle = Float.NaN;
        int revision = -1;
        Tex depth;
        Tex allDepth;
        Tex color;
    }

    private final int size = Options.integer("shadowMapResolution");
    private final boolean colored = Options.on("SHADOW_COLORED");
    private final boolean entities = Options.on("ENTITY_SHADOWS");
    private final boolean player = Options.on("ENTITY_SHADOWS_PLAYER");
    private final Prog trace;
    private final Prog traceColor;
    private final int fbo = glGenFramebuffers();
    private final int copyFbo = glGenFramebuffers();
    private final Tex live;
    private final Tex liveAll;
    private State front = new State();
    private State back = new State();
    private int strip = -1;
    /** The entities that cast a shadow this frame. */
    private final List<Entity> casters = new ArrayList<>();

    ShadowMap(boolean end) {
        String vertex = ShaderSource.program("/tracefx/full.vsh.glsl", end, "");
        String uniform = "uniform mat4 tfxShadowToGrid;\nuniform mat4 tfxShadowView;\n";
        trace = Prog.draw("shadow_map", vertex, ShaderSource.program("/tracefx/shadow_map.fsh.glsl", end, uniform));
        traceColor = colored ? Prog.draw("shadow_color", vertex,
                ShaderSource.program("/tracefx/shadow_map.fsh.glsl", end, uniform + "#define TFX_COLOR_PASS\n")) : null;
        for (State state : new State[] {front, back}) {
            state.depth = depth();
            if (colored) {
                state.allDepth = depth();
                state.color = Tex.create2D(GL_RGBA8, size, size, true);
            }
        }
        live = depth();
        liveAll = colored ? depth() : null;
    }

    private Tex depth() {
        return Tex.create2D(GL_DEPTH_COMPONENT32F, size, size, true);
    }

    private static Matrix4f view(State state, Vec3 from) {
        float shadowAngle = state.angle <= 0.5f ? state.angle : state.angle - 0.5f;
        float sky = shadowAngle < 0.25f ? shadowAngle + 0.75f : shadowAngle - 0.25f;
        return new Matrix4f().translate(0.0f, 0.0f, -100.0f).rotateX((float) (Math.PI / 2.0))
                .rotateZ(sky * (float) (-2.0 * Math.PI)).rotateX((float) Math.toRadians(Options.number("sunPathRotation")))
                .translate((float) (from.x - state.anchor.x), (float) (from.y - state.anchor.y), (float) (from.z - state.anchor.z));
    }

    /** Traces what is due and leaves the matrices of the visible map in the uniform block. Raw GL, state saved by the caller. */
    void update(Camera viewer, float partial, Vec3 gridMin, int revision, Runnable upload) {
        Vec3 camera = viewer.getPosition();
        findCasters(viewer, partial);
        double x = snap(camera.x);
        double y = snap(camera.y);
        double z = snap(camera.z);
        boolean first = Float.isNaN(front.angle)
                || front.anchor.distance(camera.x, camera.y, camera.z) > Options.integer("SHADOW_DISTANCE") * 0.5
                || Math.abs(front.angle - FrameState.sunAngle) > 0.01f
                || front.angle <= 0.5f != FrameState.sunAngle <= 0.5f;
        if (strip < 0) {
            boolean moved = front.anchor.x != x || front.anchor.y != y || front.anchor.z != z;
            if (first || moved || front.revision != revision || Math.abs(front.angle - FrameState.sunAngle) > ANGLE_STEP) {
                strip = 0;
            }
        }
        if (first && strip > 0) {
            strip = 0;
        }
        if (strip == 0) {
            back.anchor.set(x, y, z);
            back.angle = FrameState.sunAngle;
            back.revision = revision;
        }
        while (strip >= 0) {
            traceStrip(gridMin);
            if (++strip == STRIPS) {
                strip = -1;
                State done = back;
                back = front;
                front = done;
            }
            if (!first) {
                break;
            }
        }
        Matrix4f shadow = view(front, camera);
        FrameUniforms.set("shadowModelView", shadow);
        FrameUniforms.set("shadowModelViewInverse", new Matrix4f(shadow).invert());
        upload.run();
        boolean copied = !casters.isEmpty();
        if (copied) {
            copy(front.depth, live);
        }
        if (colored) {
            if (copied) {
                copy(front.allDepth, liveAll);
            }
            Pipeline.bind("shadowtex0", copied ? liveAll : front.allDepth);
            Pipeline.bind("shadowcolor0", front.color);
        }
        Pipeline.bind("shadowtex1", copied ? live : front.depth);
    }

    private void findCasters(Camera camera, float partial) {
        casters.clear();
        Minecraft mc = Minecraft.getInstance();
        if (mc.level == null) {
            return;
        }
        if (entities) {
            for (Entity entity : mc.level.entitiesForRendering()) {
                addCaster(entity, camera.getPosition(), partial);
            }
        } else if (player && camera.getEntity() != null && mc.level.getEntity(camera.getEntity().getId()) == camera.getEntity()) {
            addCaster(camera.getEntity(), camera.getPosition(), partial);
        }
    }

    private void addCaster(Entity entity, Vec3 eye, float partial) {
        double reach = Math.min(Options.integer("SHADOW_DISTANCE"), ENTITY_REACH);
        if (!entity.isInvisible() && !entity.isSpectator() && place(entity, eye, partial).lengthSqr() <= reach * reach) {
            casters.add(entity);
        }
    }

    private static float partial(Entity entity, float partial) {
        return entity.level().tickRateManager().isEntityFrozen(entity) ? 1.0f : partial;
    }

    /** From the camera. */
    private static Vec3 place(Entity entity, Vec3 eye, float partial) {
        float at = partial(entity, partial);
        return new Vec3(Mth.lerp(at, entity.xOld, entity.getX()) - eye.x, Mth.lerp(at, entity.yOld, entity.getY()) - eye.y,
                Mth.lerp(at, entity.zOld, entity.getZ()) - eye.z);
    }

    private static double snap(double value) {
        return Math.floor(value / SNAP) * SNAP + SNAP * 0.5;
    }

    private void traceStrip(Vec3 gridMin) {
        Matrix4f view = view(back, gridMin);
        int from = size * strip / STRIPS;
        int to = size * (strip + 1) / STRIPS;
        glViewport(0, 0, size, size);
        glEnable(GL_SCISSOR_TEST);
        glScissor(0, from, size, to - from);
        glEnable(GL_DEPTH_TEST);
        glDepthFunc(GL_ALWAYS);
        glDepthMask(true);
        for (int pass = 0; pass < (colored ? 2 : 1); pass++) {
            target(pass == 0 ? back.depth : back.allDepth, pass == 0 ? null : back.color);
            if (pass == 1) {
                Pipeline.bind("shadowtex1", back.depth);
            }
            Prog prog = pass == 0 ? trace : traceColor;
            prog.use();
            prog.set("tfxShadowView", view);
            prog.set("tfxShadowToGrid", new Matrix4f(view).invert());
            glDrawArrays(GL_TRIANGLES, 0, 3);
        }
        glDepthMask(false);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_SCISSOR_TEST);
    }

    private void target(Tex depth, Tex color) {
        glBindFramebuffer(GL_FRAMEBUFFER, fbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, depth.id, 0);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, color == null ? 0 : color.id, 0);
        glDrawBuffer(color == null ? GL_NONE : GL_COLOR_ATTACHMENT0);
        glReadBuffer(GL_NONE);
    }

    private void copy(Tex from, Tex to) {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, copyFbo);
        glFramebufferTexture2D(GL_READ_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, from.id, 0);
        glReadBuffer(GL_NONE);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, fbo);
        glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, to.id, 0);
        glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, 0, 0);
        glDrawBuffer(GL_NONE);
        glBlitFramebuffer(0, 0, size, size, 0, 0, size, size, GL_DEPTH_BUFFER_BIT, GL_NEAREST);
    }

    /** Draws the models of players and entities through the game's own renderers. */
    void drawEntities(Camera camera, float partial, MultiBufferSource.BufferSource buffers) {
        Minecraft mc = Minecraft.getInstance();
        if (casters.isEmpty()) {
            return;
        }
        Vec3 eye = camera.getPosition();
        EntityRenderDispatcher dispatcher = mc.getEntityRenderDispatcher();
        dispatcher.prepare(mc.level, camera, mc.crosshairPickEntity);
        dispatcher.setRenderShadow(false);
        boolean hitBoxes = dispatcher.shouldRenderHitBoxes();
        dispatcher.setRenderHitBoxes(false);
        // Shaders without a shadow version keep this projection, which moves everything they draw out of view.
        RenderSystem.backupProjectionMatrix();
        RenderSystem.setProjectionMatrix(new Matrix4f().zero(), VertexSorting.DISTANCE_TO_ORIGIN);
        Matrix4fStack modelView = RenderSystem.getModelViewStack();
        modelView.pushMatrix();
        modelView.identity();
        RenderSystem.applyModelViewMatrix();
        Phase before = Pipeline.phase();
        Pipeline.setPhase(Phase.SHADOW);
        try {
            target(live, null);
            glViewport(0, 0, size, size);
            PoseStack pose = new PoseStack();
            for (Entity entity : casters) {
                float entityPartial = partial(entity, partial);
                Vec3 place = place(entity, eye, partial);
                float yaw = Mth.lerp(entityPartial, entity.yRotO, entity.getYRot());
                dispatcher.render(entity, place.x, place.y, place.z, yaw, entityPartial, pose, buffers, LightTexture.FULL_BRIGHT);
            }
            buffers.endBatch();
        } finally {
            Pipeline.setPhase(before);
            modelView.popMatrix();
            RenderSystem.applyModelViewMatrix();
            RenderSystem.restoreProjectionMatrix();
            dispatcher.setRenderShadow(true);
            dispatcher.setRenderHitBoxes(hitBoxes);
            // The caller has just put its state back, these belong to it.
            Pipeline.STATE.restoreTarget();
            if (colored) {
                mergeEntities();
            }
        }
    }

    /** With colored shadows there is a second map that also needs the entities: whatever is nearest in either. */
    private void mergeEntities() {
        GlState state = Pipeline.STATE;
        state.save();
        target(liveAll, null);
        glEnable(GL_DEPTH_TEST);
        glDepthFunc(GL_LESS);
        glDepthMask(true);
        glViewport(0, 0, size, size);
        Pipeline.copyDepth(live.id);
        state.restore();
    }

    void delete() {
        trace.delete();
        if (traceColor != null) {
            traceColor.delete();
        }
        for (State state : new State[] {front, back}) {
            state.depth.delete();
            if (colored) {
                state.allDepth.delete();
                state.color.delete();
            }
        }
        live.delete();
        if (liveAll != null) {
            liveAll.delete();
        }
        glDeleteFramebuffers(fbo);
        glDeleteFramebuffers(copyFbo);
    }
}
