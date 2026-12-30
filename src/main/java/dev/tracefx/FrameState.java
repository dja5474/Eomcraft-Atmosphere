package dev.tracefx;

import static java.lang.Math.*;

import java.util.HashMap;
import java.util.Map;
import java.util.Set;
import net.minecraft.client.Camera;
import net.minecraft.client.Minecraft;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.renderer.GameRenderer;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Holder;
import net.minecraft.tags.BiomeTags;
import net.minecraft.util.Mth;
import net.minecraft.world.effect.MobEffectInstance;
import net.minecraft.world.effect.MobEffects;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.entity.HumanoidArm;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.level.LightLayer;
import net.minecraft.world.level.biome.Biome;
import net.minecraft.world.phys.Vec3;
import org.joml.Matrix4f;
import org.joml.Vector3f;

/** Works out the per-frame uniform values. The custom ones follow the formulas in Trace's shaders.properties. */
public final class FrameState {
    /** Positions are wrapped by this much, a multiple of every period the shaders use, to keep float precision. */
    private static final double WRAP = 32768.0;
    private static final float SHADOW_FAR = 256.0f;

    private static final Map<String, Float> SMOOTHED = new HashMap<>();
    private static long lastNanos;
    private static double time;
    private static double dt;
    private static int frame;
    private static double lastX;
    private static double lastY;
    private static double lastZ;
    private static Matrix4f lastModelView;
    private static Matrix4f lastProjection;

    /** Camera position minus this is the wrapped position. */
    public static double shiftX;
    public static double shiftZ;
    public static Matrix4f modelView = new Matrix4f();
    public static Matrix4f projection = new Matrix4f();
    public static boolean overworldSky;
    public static float sunAngle;
    public static float skyAngle;

    private FrameState() {
    }

    public static void reset() {
        SMOOTHED.clear();
        lastModelView = null;
    }

    public static int frame() {
        return frame;
    }

    public static double seconds() {
        return time;
    }

    /**
     * @param view the camera rotation
     * @param gameProjection the projection the game draws with, which includes view bobbing
     * @param cleanProjection the same without view bobbing
     */
    public static void update(Camera camera, float partial, Matrix4f view, Matrix4f gameProjection, Matrix4f cleanProjection) {
        Minecraft mc = Minecraft.getInstance();
        ClientLevel level = mc.level;
        long now = System.nanoTime();
        dt = lastNanos == 0 ? 0.0 : min((now - lastNanos) * 1.0e-9, 1.0);
        lastNanos = now;
        time = (time + dt) % 3600.0;
        frame = (frame + 1) % 720720;
        if (TraceFX.FROZEN) {
            dt = 1.0;
            time = 100.0;
            frame &= 3;
        }

        Vec3 cam = camera.getPosition();
        shiftX = rint(cam.x / WRAP) * WRAP;
        shiftZ = rint(cam.z / WRAP) * WRAP;
        double x = cam.x - shiftX;
        double y = cam.y;
        double z = cam.z - shiftZ;

        // The game bobs the view in the projection. The shaders want it in the view matrix, like Iris does it.
        Matrix4f bob = new Matrix4f(cleanProjection).invert().mul(gameProjection);
        modelView = new Matrix4f(bob).mul(view);
        projection = new Matrix4f(cleanProjection);
        FrameUniforms.set("tfxBob", bob);
        FrameUniforms.set("tfxBobInverse", new Matrix4f(bob).invert());
        FrameUniforms.set("gbufferModelView", modelView);
        FrameUniforms.set("gbufferModelViewInverse", new Matrix4f(modelView).invert());
        FrameUniforms.set("gbufferProjection", projection);
        FrameUniforms.set("gbufferProjectionInverse", new Matrix4f(projection).invert());
        if (lastModelView == null) {
            lastModelView = new Matrix4f(modelView);
            lastProjection = new Matrix4f(projection);
            lastX = cam.x;
            lastY = cam.y;
            lastZ = cam.z;
        }
        FrameUniforms.set("gbufferPreviousModelView", lastModelView);
        FrameUniforms.set("gbufferPreviousProjection", lastProjection);
        FrameUniforms.set("cameraPosition", (float) x, (float) y, (float) z);
        FrameUniforms.set("previousCameraPosition", (float) (lastX - shiftX), (float) lastY, (float) (lastZ - shiftZ));
        lastModelView = new Matrix4f(modelView);
        lastProjection = new Matrix4f(projection);
        lastX = cam.x;
        lastY = cam.y;
        lastZ = cam.z;

        Entity entity = camera.getEntity();
        Vec3 eye = entity.getEyePosition(partial);
        FrameUniforms.set("eyePosition", (float) (eye.x - shiftX), (float) eye.y, (float) (eye.z - shiftZ));
        FrameUniforms.set("relativeEyePosition", (float) (cam.x - eye.x), (float) (cam.y - eye.y), (float) (cam.z - eye.z));
        FrameUniforms.set("tfxCameraBlock", (int) floor(x), (int) floor(y), (int) floor(z));
        FrameUniforms.set("tfxCameraFract", (float) (x - floor(x)), (float) (y - floor(y)), (float) (z - floor(z)));

        int width = mc.getMainRenderTarget().width;
        int height = mc.getMainRenderTarget().height;
        FrameUniforms.set("resolution", width, (float) height);
        FrameUniforms.set("resolutionInv", 1.0f / width, 1.0f / height);
        FrameUniforms.set("viewWidth", (float) width);
        FrameUniforms.set("viewHeight", (float) height);
        FrameUniforms.set("near", 0.05f);
        FrameUniforms.set("far", mc.options.getEffectiveRenderDistance() * 16.0f);
        FrameUniforms.set("frameTimeCounter", (float) time);
        FrameUniforms.set("flickerTime", (float) time);
        FrameUniforms.set("frameCounter", frame);
        FrameUniforms.set("isEyeInWater", switch (camera.getFluidInCamera()) {
            case WATER -> 1;
            case LAVA -> 2;
            case POWDER_SNOW -> 3;
            default -> 0;
        });
        FrameUniforms.set("isRightHanded", mc.options.mainHand().get() == HumanoidArm.RIGHT);
        FrameUniforms.set("screenBrightness", mc.options.gamma().get().floatValue());

        BlockPos eyeBlock = BlockPos.containing(eye);
        int block = level.getBrightness(LightLayer.BLOCK, eyeBlock) * 16;
        int sky = level.getBrightness(LightLayer.SKY, eyeBlock) * 16;
        FrameUniforms.set("eyeBrightness", block, sky);
        float skySmooth = smooth("eyeSky", sky, 10.0f);
        FrameUniforms.set("eyeBrightnessSmooth", round(smooth("eyeBlock", block, 10.0f)), round(skySmooth));

        float night = 0.0f;
        float darkness = 0.0f;
        float darknessLight = 0.0f;
        if (entity instanceof LivingEntity living) {
            if (living.hasEffect(MobEffects.NIGHT_VISION)) {
                night = GameRenderer.getNightVisionScale(living, partial);
            } else if (mc.player != null && mc.player.getWaterVision() > 0.0f && living.hasEffect(MobEffects.CONDUIT_POWER)) {
                night = mc.player.getWaterVision();
            }
            MobEffectInstance effect = living.getEffect(MobEffects.DARKNESS);
            if (effect != null) {
                float option = mc.options.darknessEffectScale().get().floatValue();
                darkness = effect.getFactorData().map(data -> data.getFactor(living, partial)).orElse(1.0f) * option;
                darknessLight = max(0.0f, Mth.cos((living.tickCount - partial) * (float) PI * 0.025f) * 0.45f * darkness) * option;
            }
        }
        FrameUniforms.set("nightVision", night);
        FrameUniforms.set("darknessFactor", darkness);
        FrameUniforms.set("darknessLightFactor", darknessLight);

        long day = level.getDayTime();
        int worldTime = (int) floorMod(day, 24000L);
        int worldDay = (int) floorDiv(day, 24000L);
        FrameUniforms.set("worldTime", worldTime);
        FrameUniforms.set("worldDay", worldDay);
        FrameUniforms.set("moonPhase", level.getMoonPhase());
        float rain = level.getRainLevel(partial);
        float thunder = level.getThunderLevel(partial);
        FrameUniforms.set("rainStrength", rain);
        FrameUniforms.set("thunderStrength", thunder);
        FrameUniforms.set("wetness", smooth("wetness", rain, rain > 0.0f ? 600.0f : 200.0f));

        boolean skylight = level.dimensionType().hasSkyLight();
        boolean ceiling = level.dimensionType().hasCeiling();
        overworldSky = skylight && !ceiling && !Float.isNaN(level.effects().getCloudHeight());
        FrameUniforms.set("hasSkylight", skylight);
        FrameUniforms.set("hasCeiling", ceiling);
        FrameUniforms.set("overworldSky", overworldSky);

        skyAngle = level.getTimeOfDay(partial);
        sunAngle = skyAngle < 0.75f ? skyAngle + 0.25f : skyAngle - 0.75f;
        FrameUniforms.set("sunAngle", sunAngle);
        celestial();
        biome(level, eyeBlock, rain, (float) y);
        light(worldDay, worldTime, rain, skylight, ceiling, skySmooth);
        storms(rain);
    }

    /** The fog the game set up, which GAME_FOG draws in the composite passes. */
    public static void fog(Camera camera, float partial, float start, float end, float[] color) {
        Vec3 sky = Minecraft.getInstance().level.getSkyColor(camera.getPosition(), partial);
        FrameUniforms.set("skyColor", (float) sky.x, (float) sky.y, (float) sky.z);
        FrameUniforms.set("fogColor", color[0], color[1], color[2]);
        FrameUniforms.set("fogStart", start);
        FrameUniforms.set("fogEnd", end);
    }

    private static void celestial() {
        float tilt = Options.number("sunPathRotation");
        float radians = (float) toRadians(tilt);
        Matrix4f path = new Matrix4f(modelView).rotateY((float) toRadians(-90.0)).rotateZ(radians)
                .rotateX(skyAngle * (float) (2.0 * PI));
        Vector3f sun = path.transformDirection(new Vector3f(0.0f, 100.0f, 0.0f));
        Vector3f moon = new Vector3f(sun).negate();
        boolean day = sunAngle <= 0.5f;
        FrameUniforms.set("sunPosition", sun);
        FrameUniforms.set("moonPosition", moon);
        FrameUniforms.set("shadowLightPosition", day ? sun : moon);
        FrameUniforms.set("upPosition", modelView.transformDirection(new Vector3f(0.0f, 100.0f, 0.0f)));

        float reach = Options.integer("SHADOW_DISTANCE");
        Matrix4f ortho = new Matrix4f().setOrtho(-reach, reach, -reach, reach, 0.05f, SHADOW_FAR);
        FrameUniforms.set("shadowProjection", ortho);
        FrameUniforms.set("shadowProjectionInverse", new Matrix4f(ortho).invert());
    }

    private static void biome(ClientLevel level, BlockPos pos, float rain, float eyeAltitude) {
        Holder<Biome> holder = level.getBiome(pos);
        float temperature = holder.value().getBaseTemperature();
        float rainfall = holder.value().getModifiedClimateSettings().downfall();
        String id = holder.unwrapKey().map(key -> key.location().toString()).orElse("");
        float warm = smooth("warm", ramp(temperature - 0.95f, 0.45f) * (1.0f - ramp(rainfall - 0.50f, 0.30f)), 16.0f);
        float cold = smooth("cold", ramp(0.45f - temperature, 0.45f), 16.0f);
        float humid = smooth("humid", ramp(rainfall - 0.65f, 0.30f), 16.0f);
        boolean swamp = id.endsWith(":swamp") || id.endsWith(":mangrove_swamp") || holder.is(net.minecraftforge.common.Tags.Biomes.IS_SWAMP);
        float swampy = smooth("swamp", swamp ? 1.0f : 0.0f, 16.0f);
        float cherry = smooth("cherry", id.equals("minecraft:cherry_grove") ? 1.0f : 0.0f, 16.0f);
        float jungle = smooth("jungle", holder.is(BiomeTags.IS_JUNGLE) ? 1.0f
                : ramp(temperature - 0.85f, 0.10f) * ramp(rainfall - 0.80f, 0.10f), 16.0f);
        float flower = 0.5f * ramp(temperature - 0.45f, 0.15f) * ramp(1.0f - temperature, 0.10f)
                * ramp(rainfall - 0.30f, 0.15f) * ramp(0.95f - rainfall, 0.10f);
        if (Set.of("minecraft:flower_forest", "minecraft:sunflower_plains", "minecraft:meadow").contains(id)) {
            flower = 1.0f;
        } else if (Set.of("minecraft:plains", "minecraft:forest", "minecraft:birch_forest",
                "minecraft:old_growth_birch_forest").contains(id)) {
            flower = 0.5f;
        }
        FrameUniforms.set("airClimateWarm", warm);
        FrameUniforms.set("airClimateCold", cold);
        FrameUniforms.set("airClimateHumid", humid);
        FrameUniforms.set("airBiomeSwamp", swampy);
        FrameUniforms.set("airBiomeCherry", cherry);
        FrameUniforms.set("airBiomeJungle", jungle);
        FrameUniforms.set("airBiomeRiver", smooth("river", holder.is(BiomeTags.IS_RIVER) ? 1.0f : 0.0f, 16.0f));
        FrameUniforms.set("airBiomeBadlands", smooth("badlands", holder.is(BiomeTags.IS_BADLANDS) ? 1.0f : 0.0f, 16.0f));
        FrameUniforms.set("airBiomeFlower", smooth("flower", flower, 16.0f));
        FrameUniforms.set("airBiomeDark", smooth("dark", id.equals("minecraft:deep_dark") ? 2.0f
                : id.equals("minecraft:dark_forest") ? 1.0f : 0.0f, 16.0f));
        FrameUniforms.set("blizzardAmount", smooth("blizzard", rain * ramp(0.45f - temperature, 0.45f), 10.0f));
        FrameUniforms.set("cloudRainTrail", smooth("rainTrail", rain, 1.0f));
        FrameUniforms.set("stormFloor", smooth("stormFloor", eyeAltitude - 3.0f, 20.0f));
        FrameUniforms.set("mistFloor", smooth("mistFloor", eyeAltitude - 1.62f, 30.0f));

        Vector3f tint = new Vector3f(1.0f);
        tint.lerp(new Vector3f(1.16f, 0.98f, 0.78f), warm);
        tint.lerp(new Vector3f(0.82f, 0.93f, 1.10f), cold);
        tint.lerp(new Vector3f(0.87f, 1.05f, 0.87f), humid);
        tint.lerp(new Vector3f(0.90f, 1.04f, 0.93f), jungle);
        tint.lerp(new Vector3f(0.93f, 1.02f, 0.66f), swampy);
        tint.lerp(new Vector3f(1.12f, 0.90f, 1.00f), cherry);
        tint.div(max(luma(tint), 0.25f));
        float strength = Options.number("AMBIENT_AIR_TINT_STRENGTH");
        tint = new Vector3f(1.0f).lerp(tint, strength);
        float luminance = luma(tint);
        tint = new Vector3f(luminance).lerp(tint, 1.35f).max(new Vector3f());
        tint.mul(luminance / max(luma(tint), 1.0e-3f));
        FrameUniforms.set("airBiomeTint", tint);
    }

    private static void light(int worldDay, int worldTime, float rain, boolean skylight, boolean ceiling, float skySmooth) {
        double tilt = toRadians(Options.number("sunPathRotation"));
        double hour = (sunAngle - 0.25) * 2.0 * PI;
        FrameUniforms.set("sunPathIrisDir", (float) -sin(hour), (float) (cos(hour) * cos(tilt)), (float) (-cos(hour) * sin(tilt)));
        double sunY = cos(hour) * cos(tilt);
        int seasons = Options.integer("SUN_SEASONS");
        if (seasons > 0) {
            double lat = -tilt;
            double year = (floorMod(worldDay, seasons) + worldTime / 24000.0) / seasons;
            double season = sin(2.0 * PI * year) * (lat < 0.0 ? -1.0 : 1.0);
            double sinDecl = sin(toRadians(23.44)) * season;
            double cosDecl = sqrt(1.0 - sinDecl * sinDecl);
            double arc = acos(max(-1.0, min(1.0, -tan(lat) * sinDecl / cosDecl)));
            double turned = hour + (arc - PI / 2.0) * sin(hour);
            double meridian = cosDecl * cos(turned);
            sunY = sin(lat) * sinDecl + cos(lat) * meridian;
            FrameUniforms.set("sunPathDirection", (float) (-cosDecl * sin(turned)), (float) sunY,
                    (float) (sin(lat) * meridian - cos(lat) * sinDecl));
        }
        float y = (float) sunY;
        boolean day = sunAngle <= 0.5f;
        float lightY = day ? y : -y;
        FrameUniforms.set("naturalSunStrength", overworldSky
                ? (day ? 1.0f : 0.45f) * ease(ramp(lightY - 0.035f, 0.11f)) * (1.0f - 0.78f * rain) : 0.0f);
        float dayShare = ease(ramp(y + 0.08f, 0.20f));
        float low = 1.0f - ease(ramp(y - 0.05f, 0.43f));
        Vector3f sun = new Vector3f(mix(0.88f, mix(1.12f, 1.32f, low), dayShare), mix(0.96f, mix(1.01f, 0.96f, low), dayShare),
                mix(1.18f, mix(0.82f, 0.56f, low), dayShare)).lerp(new Vector3f(1.0f), 0.70f * rain);
        FrameUniforms.set("naturalSunTint", sun.div(max(luma(sun), 1.0e-4f)));
        Vector3f sky = new Vector3f(mix(0.80f, 0.86f, dayShare), mix(0.91f, mix(0.96f, 0.91f, low), dayShare),
                mix(1.24f, mix(1.16f, 1.20f, low), dayShare)).lerp(new Vector3f(1.0f), 0.65f * rain);
        FrameUniforms.set("naturalSkyTint", sky.div(max(luma(sky), 1.0e-4f)));
        Vector3f cave = skylight ? new Vector3f(0.86f, 0.93f, 1.12f)
                : ceiling ? new Vector3f(1.10f, 0.92f, 0.82f) : new Vector3f(0.96f, 0.88f, 1.12f);
        FrameUniforms.set("naturalCaveTint", cave.div(luma(cave)));

        float sssDay = ease(ramp(y + 0.04f, 0.14f));
        float sssLow = 1.0f - ease(ramp(y - 0.05f, 0.40f));
        float gain = (overworldSky ? 0.42f : 0.0f) * ease(ramp(lightY - 0.02f, 0.14f)) * mix(0.18f, 1.0f, sssDay) * (1.0f - 0.80f * rain);
        FrameUniforms.set("foliageSssTint", mix(0.84f, mix(1.12f, 1.36f, sssLow), sssDay) * gain,
                mix(0.96f, mix(1.05f, 0.95f, sssLow), sssDay) * gain, mix(1.18f, mix(0.72f, 0.48f, sssLow), sssDay) * gain);
        FrameUniforms.set("skyWeatherShown", ease(ramp(skySmooth / 240.0f - 0.15f, 0.7f)));
    }

    private static void storms(float rain) {
        double t = time;
        double period = 211.76471;
        double roll = fract(sin(floor(t / period) * 12.9898) * 43758.5453);
        FrameUniforms.set("dustStormCycle", (float) (0.7 + 0.3 * roll) * ease(ramp((float) (t % period), 12.0f))
                * (1.0f - ease(ramp((float) (t % period) - 134.0f, 16.0f))));
        float storm = 0.0f;
        if (Options.on("WEATHER_SANDSTORM")) {
            double slot = floor(t / 600.0);
            double chance = fract(sin(slot * 78.233 + 4.7) * 43758.5453);
            float at = (float) (t - slot * 600.0 - 60.0 - 120.0 * fract(chance * 7.31 + 0.13));
            if (chance < Options.integer("WEATHER_SANDSTORM_FREQUENCY") * 0.01) {
                storm = (float) (0.75 + 0.25 * fract(chance * 13.7 + 0.61)) * ease(ramp(at, 25.0f))
                        * (1.0f - ease(ramp(at - 155.0f, 25.0f)));
            }
        }
        FrameUniforms.set("sandstormCycle", storm);
        FrameUniforms.set("tfxWhiteout", Effects.whiteout());
        FrameUniforms.set("stormAmount", overworldSky
                ? clamp(max(storm * clamp(SMOOTHED.get("warm")) * Options.number("WEATHER_SANDSTORM_STRENGTH"), Effects.sand())) : 0.0f);
    }

    /** Iris' smooth(): a half-life given in tenths of a second. */
    private static float smooth(String key, float target, float halfLife) {
        Float old = SMOOTHED.get(key);
        float value = old == null ? target : (float) (target + (old - target) * exp(-dt * log(2.0) / (halfLife * 0.1)));
        SMOOTHED.put(key, value);
        return value;
    }

    private static float ramp(float x, float width) {
        return clamp(x / width);
    }

    private static float clamp(float x) {
        return max(0.0f, min(1.0f, x));
    }

    private static float ease(float x) {
        return x * x * (3.0f - 2.0f * x);
    }

    private static float mix(float a, float b, float t) {
        return a + (b - a) * t;
    }

    private static double fract(double x) {
        return x - floor(x);
    }

    private static float luma(Vector3f c) {
        return 0.2126f * c.x + 0.7152f * c.y + 0.0722f * c.z;
    }
}
