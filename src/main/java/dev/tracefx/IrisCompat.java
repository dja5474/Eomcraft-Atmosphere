package dev.tracefx;

import java.lang.invoke.MethodHandle;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.MethodType;

/** Iris may be installed next to this mod. While one of its shader packs is in use, Trace makes way for it. */
public final class IrisCompat {
    private static final MethodHandle IN_USE = find();
    /** Chunk building asks from other threads, so the answer is kept here. */
    private static volatile boolean packInUse;

    private IrisCompat() {
    }

    private static MethodHandle find() {
        if (!TraceFX.loaded("iris") && !TraceFX.loaded("oculus")) {
            return null;
        }
        try {
            Class<?> api = Class.forName("net.irisshaders.iris.api.v0.IrisApi");
            MethodHandles.Lookup lookup = MethodHandles.publicLookup();
            Object instance = lookup.findStatic(api, "getInstance", MethodType.methodType(api)).invoke();
            return lookup.findVirtual(api, "isShaderPackInUse", MethodType.methodType(boolean.class)).bindTo(instance);
        } catch (Throwable e) {
            TraceFX.LOG.error("This version of Iris is not known, its shader packs are not noticed", e);
            return null;
        }
    }

    public static boolean packInUse() {
        return packInUse;
    }

    /** On the render thread, before a frame. Returns true when the answer has changed. */
    static boolean update() {
        boolean now = false;
        if (IN_USE != null) {
            try {
                now = (boolean) IN_USE.invoke();
            } catch (Throwable e) {
                now = packInUse;
            }
        }
        boolean changed = now != packInUse;
        packInUse = now;
        return changed;
    }
}
