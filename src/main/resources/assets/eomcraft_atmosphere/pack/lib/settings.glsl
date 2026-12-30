#ifndef SETTINGS_GLSL
#define SETTINGS_GLSL

#define info1 0 // [0]
#define info2 0 // [0]

#define STYLE 0 // [0 1 2]

#define GRADE_MUTE 0 // [0 25 50 75 100]
#define NIGHT_DARKNESS 0 // [0 25 50 75 100]
#define NIGHT_MIST 0 // [0 25 50 75 100]
#define FOG_BANDS 0 // [0 4 6 8]
#define VIGNETTE 0 // [0 25 50 75 100]
#define FILM_GRAIN 0 // [0 25 50 75 100]
#define LIGHT_FLICKER 0 // [0 25 50 75 100]

#define HDR
#define HDR_PRECISION 0 // [0 1]
#define HDR_SUN 0.75 // [0.50 0.75 1.00 1.25 1.50 1.75 2.00 2.50 3.00]
#define HDR_EMISSIVE 2.25 // [1.00 1.50 2.00 2.25 2.50 2.75 3.00 4.00]
#define HDR_GLOW_SIZE 4.00 // [0.50 0.75 1.00 1.10 1.20 1.30 1.50 1.75 2.00 2.25 2.50 2.75 3.00 3.25 3.50 3.75 4.00]

#define OUTLINE_ENABLED
#define OUTLINE_STYLE 1 // [0 1]
#define OUTLINE_INTENSITY 1.0 // [0.35 0.50 0.75 1.0 1.25 1.50]
#define OUTLINE_THICKNESS 2 // [1 2 3 4]
#define OUTLINE_THRESHOLD 0.055 // [0.008 0.014 0.020 0.035 0.055 0.080]
#define OUTLINE_SOFTNESS 0.80 // [0.05 0.20 0.35 0.50 0.65 0.80 1.00]
#define OUTLINE_SATURATION 1.60 // [1.0 1.20 1.40 1.60 1.80]
#define OUTLINE_BRIGHTNESS 1.25 // [1.0 1.25 1.55 1.85 2.20]
#define OUTLINE_WORLD_SCALED
#define OUTLINE_DISTANCE_FADE 0.35 // [0.0 0.35 0.65 1.0]
#define OUTLINE_APPARENT_FADE 0.65 // [0.0 0.35 0.65 1.0]
#define OUTLINE_ATMOSPHERIC_FOG

#define OUTLINE_HALO
#define OUTLINE_HALO_RADIUS 1 // [1 2 3 4 5]
#define OUTLINE_HALO_STRENGTH 0.55 // [0.20 0.35 0.55 0.75 1.0]
#define OUTLINE_SKY_BLEED
#define OUTLINE_SKY_BLEED_RADIUS 5 // [2 3 5 8 12]
#if OUTLINE_STYLE == 1
#undef OUTLINE_HALO
#undef OUTLINE_SKY_BLEED
#endif

#define OUTLINE_PARTICLES
//#define OUTLINE_SPRITE_PARTICLES
#define OUTLINE_PARTICLE_CORE_STRENGTH 0.50 // [0.0 0.25 0.50 0.75 1.0]
#define OUTLINE_PARTICLE_HALO_STRENGTH 0.0 // [0.0 0.15 0.30 0.45 0.60]
#define OUTLINE_TRANSLUCENT_BLOCKS
#define OUTLINE_IGNORE_FOLIAGE
#define VANILLA_PARTICLES

#define GODRAYS
#define GODRAY_STEPS 12 // [8 12 16 24]
#define GODRAY_STRENGTH 0.50 // [0.15 0.25 0.35 0.50 0.70]
#define GODRAY_DECAY 0.94 // [0.88 0.91 0.94 0.97]
#define MOON_GODRAYS
#define MOON_GODRAY_STRENGTH 0.50 // [0.00 0.10 0.20 0.30 0.35 0.40 0.50 0.60 0.75 1.00]
#define WORLD_SHAFTS
#define WORLD_SHAFT_MODE 1 // [0 1]
#define WORLD_SHAFT_STRENGTH 0.50 // [0.10 0.20 0.30 0.40 0.50]

#define SHADOWS
#define SHADOW_DARKNESS 0.60 // [0.00 0.15 0.30 0.35 0.40 0.45 0.60 0.75 0.85]
#define SHADOW_PIXEL 16 // [0 8 16 32 64]
//#define SHADOW_COLORED
#define LEAF_SHADOWS
#define PLANT_SHADOWS
//#define ENTITY_SHADOWS
#define ENTITY_SHADOWS_PLAYER

#define NATURAL_LIGHT
#define CAVE_BRIGHTNESS 1.00 // [0.00 0.25 0.50 0.75 1.00 1.25 1.50 2.00]
#define FOLIAGE_SSS
//#define STYLE_LIGHT
#define SHADOW_BIOME_TINT
//#define CINEMATIC_LIGHT
#define CINEMATIC_STRENGTH 0.25 // [0.25 0.50 0.75 1.00 1.25 1.50]
#define RIM_LIGHT 20 // [0 20 40 60 80 100]
#define RIM_LIGHT_WIDTH 1 // [1 2 3 4]
#define RIM_LIGHT_FOLIAGE 0 // [0 25 50 75 100]
#define STYLE_KEY_HUE 40 // [0 20 40 60 80 100 120 140 160 180 200 220 240 260 280 300 320 340]
#define STYLE_KEY_STRENGTH 0.20 // [0.00 0.10 0.20 0.30 0.40 0.50 0.60 0.80 1.00]
#define STYLE_PALETTE 0.25 // [0.00 0.25 0.40 0.55 0.70 0.85 1.00]
#define STYLE_NEON 0.00 // [0.00 0.10 0.20 0.40 0.60 0.80 1.00 1.50 2.00]

const int shadowMapResolution = 512; // [256 512 1024 2048]
#define SHADOW_DISTANCE 48 // [32 48 64 96 128]
#if SHADOW_DISTANCE == 48
const float shadowDistance = 48.0;
#elif SHADOW_DISTANCE == 64
const float shadowDistance = 64.0;
#elif SHADOW_DISTANCE == 96
const float shadowDistance = 96.0;
#elif SHADOW_DISTANCE == 128
const float shadowDistance = 128.0;
#else
const float shadowDistance = 32.0;
#endif
const float shadowIntervalSize = 8.0;

#define CLOUD_STYLE 3 // [0 2 3]
#define CLOUD_MORPH_SPEED 0.25 // [0.00 0.01 0.05 0.10 0.25 0.50 1.00]
#define CLOUD_COVERAGE 1.00 // [0.50 0.75 1.00 1.25 1.50]
#define ANIME_CLOUD_COVERAGE 1.25 // [0.50 0.75 1.00 1.25 1.50]
#define CLOUD_HEIGHT 288 // [96 128 160 192 224 256 288 320 352 384 416 448]
#define CLOUD_SECOND_LAYER
#define CLOUD_SPREAD 0.15 // [0.00 0.15 0.30 0.45]
#define CLOUD_OPACITY 0.50 // [0.00 0.10 0.20 0.30 0.40 0.50 0.60 0.70 0.80 0.90 1.00]

#define SKY_BIOME_TINT
#define SKY_VIVID_SUNSET 25 // [0 25 50 75 100]
#define NIGHT_SKY
//#define BLOOD_MOON
#define METEOR_INTERVAL 60 // [0 60 120 180 300]
const float sunPathRotation = -40.0; // [-60.0 -50.0 -40.0 -30.0 -20.0 -10.0 0.0 10.0 20.0 30.0 40.0 50.0 60.0]
#define SUN_SEASONS 168 // [0 8 24 48 96 168 365]

#define ATMOSPHERE_FOG
#define FOG_DENSITY 0.20 // [0.15 0.20 0.25 0.40 0.60 0.80 1.00]
#define GAME_FOG

#define ATMOSPHERE_VOLUMETRIC
#define AIR_FROXELS
//#define DESERT_DUST
#define DESERT_DUST_PUFFS 15 // [0 15 25 50 75 100 150 200]
#define DESERT_DUST_DRIFT 100 // [0 25 50 75 100 150 200]
#define DESERT_DUST_WIND 0.00 // [0.00 0.25 0.50 1.00]
#define DESERT_DUST_OPACITY 1.00 // [0.25 0.50 0.75 1.00]
#define DESERT_DUST_BRIGHTNESS 1.00 // [0.70 0.80 0.90 1.00 1.10 1.20 1.30]
#define DESERT_DUST_SATURATION 1.00 // [0.00 0.25 0.50 0.75 1.00 1.25 1.50]
#define DESERT_DUST_WARMTH 0.00 // [-1.00 -0.75 -0.50 -0.25 0.00 0.25 0.50 0.75 1.00]
#define DESERT_DUST_GROUND_COLOR 1.00 // [0.00 0.25 0.50 0.75 1.00]
#define WEATHER_SANDSTORM
#define WEATHER_SANDSTORM_STRENGTH 1.00 // [0.25 0.50 0.75 1.00]
#define WEATHER_SANDSTORM_FREQUENCY 75 // [25 50 75 100]
#define WEATHER_BLIZZARD
#define BIOME_MOTES
#define POLLEN_DENSITY 0.08 // [0.00 0.01 0.02 0.03 0.05 0.08 0.10 0.15 0.20 0.25]
#define ATMOSPHERE_DENSITY 0.75 // [0.50 0.75 1.00 1.50 2.00 3.00]
//#define ATMOSPHERE_MORNING_MIST
#define ATMOSPHERE_CAVE_DUST
#define CAVE_DUST_AMOUNT 1.00 // [0.10 0.25 0.50 0.75 1.00]
#define RAIN_WETNESS
#define WAVING_PLANTS
#define WAVING_LEAVES_ONLY
#define WAVING_STYLE 0 // [0 1]
#define WAVING_STRENGTH 1.00 // [0.25 0.50 0.75 1.00 1.25 1.50 2.00]
//#define WAVING_TOUCH

#define AMBIENT_AIR_BIOME_TINT
#define AMBIENT_AIR_TINT_STRENGTH 1.75 // [0.25 0.50 0.75 1.00 1.25 1.50 1.75 2.00]

#define WATER_SURFACE
#define WATER_VERTEX_WAVES
#define WATER_CELL_DENSITY 0.90 // [0.70 0.80 0.90 1.00 1.10 1.20]
#define WATER_CELLS_STILL 1.00 // [0.00 0.10 0.20 0.30 0.40 0.50 0.60 0.70 0.80 0.90 1.00]
#define WATER_FLOW_STREAKS 0.50 // [0.00 0.10 0.20 0.30 0.40 0.50 0.60 0.70 0.80 0.90 1.00]
#define WATER_CELL_SPEED 1.00 // [0.00 0.25 0.50 0.75 1.00 1.25 1.50 2.00 3.00]
#define WATER_PIXEL_SKY 0.75 // [0.00 0.25 0.50 0.75 1.00]
//#define WATER_PIXEL_VANILLA
#define WATER_WAKES
#define WATER_BIOME_TINT 0.60 // [0.00 0.30 0.60 0.80 1.00]

#define WATER_STYLE 3 // [3 2 0 1]

#define WATER_TINT 0.35 // [0.00 0.15 0.35 0.55 0.75 0.95 1.00]
#define WATER_SURFACE_CYAN 0.35 // [0.00 0.15 0.35 0.55 0.75 0.95 1.00]

#define WATER_SECOND_FOG

#define WATER_ABSORPTION 0.24 // [0.01 0.02 0.03 0.04 0.05 0.24 0.25 0.40 0.60 0.80 1.00]
#define WATER_FOG_MAX_VERTICAL_DEPTH 9 // [1 2 3 4 6 8 9 10 12 16 20 24 32]
#define WATER_DARK_FOG_FULL_DEPTH 9 // [1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16]

#define UNDERWATER_EFFECT
#define UNDERWATER_FOG_DENSITY 0.010 // [0.000 0.010 0.020 0.030 0.040 0.050 0.060 0.070 0.080 0.090 0.100]
#define UNDERWATER_CLARITY 100 // [0 25 50 75 100]

#define BLOOM_THRESHOLD 0.65 // [0.20 0.40 0.55 0.60 0.65 0.80 1.00]

#define BLOOM_WHITES_REDUCTION 1.00 // [0.00 0.25 0.50 0.75 1.00]

#define BLOOM_WHITE_YELLOWS_REDUCTION 1.00 // [0.00 0.15 0.30 0.50 0.75 0.90 1.00]
//#define BLOOM_ENTITIES

#define GRADE_WARMTH 0.50 // [0.0 0.20 0.35 0.50 0.55 0.80]

//#define WATER_ALL_TRANSLUCENT

//#define RC
//#define RCPG_PATH_TRACED
#define RC_COLORED_LIGHT
#define RCPG_GUIDING
#define RC_STRENGTH 0.25 // [0.25 0.50 0.75 1.00 1.25 1.50 2.00 3.00]
#define RC_EMISSION 1.00 // [0.00 0.50 1.00 1.50 2.00 3.00]
#define RC_SUN_BOUNCE 0 // [0 25 50 75 100]
#define RCPG_SPP 1 // [1 2 4]
#define RCPG_TRACE_EVERY 2 // [1 2 4]
#define RCPG_RAY_LENGTH 32 // [16 24 32 48 64]
#define RC_UPDATE_INTERVAL 8 // [1 2 4 8]
#define RC_INTERVALS 1 // [0 1]
#define RC_DIRECTIONS 1 // [0 1 2]
#define RC_QUAD_VOXELS
//#define RC_MULTIBOUNCE
#define RCPG_DENOISE
#define RCPG_HISTORY 32 // [8 16 32 64]
#define RCPG_FIREFLY_CLAMP 4.0 // [2.0 4.0 8.0 16.0]
#define RC_DEBUG 0 // [0 1 2 3 4 5 6 7 8 10]
#define RC_BLOCK_SHADOWS 0 // [0 25 50 75 100]
#define RC_BLOCK_FILL 100 // [0 25 50 75 100]
#define RC_HANDHELD_LIGHT
//#define RC_FINE_VOXELS
#define RC_SOLID_LEAVES
//#define RC_ROUND_LIGHT
#define RC_LIGHT_SATURATION 2.00 // [1.00 1.25 1.50 1.75 2.00]
#define RC_LIGHT_DIRECTION 1.00 // [0.00 0.25 0.50 0.75 1.00]
#define RC_LIGHT_HAZE 0 // [0 1 2 3 4]
#define RC_LIGHT_DOMINANCE 2 // [2 4 8 16 32]
#define RC_LIGHT_RANGE 24 // [24 32 64]
#define RC_LIGHT_CACHE
#define FLOOD_LIGHT

#if defined TRACE_END
#undef NIGHT_SKY
#undef GODRAYS
#undef WORLD_SHAFTS
#undef FOLIAGE_SSS
#undef CLOUD_STYLE
#define CLOUD_STYLE 0
#endif

#if STYLE == 1
#undef NATURAL_LIGHT
#undef STYLE_LIGHT
#undef SHADOW_BIOME_TINT
#undef SKY_BIOME_TINT
#undef AMBIENT_AIR_BIOME_TINT
#undef STYLE_KEY_HUE
#define STYLE_KEY_HUE 40
#undef STYLE_KEY_STRENGTH
#define STYLE_KEY_STRENGTH 0.00
#undef STYLE_PALETTE
#define STYLE_PALETTE 0.00
#undef STYLE_NEON
#define STYLE_NEON 0.00
#undef CLOUD_MORPH_SPEED
#define CLOUD_MORPH_SPEED 0.25
#undef CLOUD_HEIGHT
#define CLOUD_HEIGHT 192
#undef SKY_VIVID_SUNSET
#define SKY_VIVID_SUNSET 0
#undef METEOR_INTERVAL
#define METEOR_INTERVAL 120
#undef WATER_FLOW_STREAKS
#define WATER_FLOW_STREAKS 1.00
#undef WATER_CELL_SPEED
#define WATER_CELL_SPEED 1.00
#undef GRADE_WARMTH
#define GRADE_WARMTH 0.0
#undef RC_LIGHT_SATURATION
#define RC_LIGHT_SATURATION 1.00
#endif

#if defined RC && (RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE) && SHADOW_DISTANCE == 48
const float VOXEL_REACH_MUL = 1.3334;
#elif defined RC && (RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE) && SHADOW_DISTANCE < 48
const float VOXEL_REACH_MUL = 1.4;
#else
const float VOXEL_REACH_MUL = 1.0;
#endif
#ifndef RC
const float shadowDistanceRenderMul = 1.0;
#elif SHADOW_DISTANCE == 48
const float shadowDistanceRenderMul = 1.3334;
#elif SHADOW_DISTANCE == 64
const float shadowDistanceRenderMul = 1.25;
#elif SHADOW_DISTANCE == 96
const float shadowDistanceRenderMul = 1.1667;
#elif SHADOW_DISTANCE == 128
const float shadowDistanceRenderMul = 1.125;
#else
const float shadowDistanceRenderMul = 1.5;
#endif
#if SHADOW_DISTANCE == 48
#if !defined RC || RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE
const float entityShadowDistanceMul = 0.67;
#else
const float entityShadowDistanceMul = 0.5025;
#endif
#elif !defined RC && SHADOW_DISTANCE == 64
const float entityShadowDistanceMul = 0.5;
#elif !defined RC && SHADOW_DISTANCE == 96
const float entityShadowDistanceMul = 0.35;
#elif !defined RC && SHADOW_DISTANCE == 128
const float entityShadowDistanceMul = 0.25;
#elif !defined RC
const float entityShadowDistanceMul = 1.0;
#elif SHADOW_DISTANCE == 64
const float entityShadowDistanceMul = 0.4;
#elif SHADOW_DISTANCE == 96
const float entityShadowDistanceMul = 0.3;
#elif SHADOW_DISTANCE == 128
const float entityShadowDistanceMul = 0.2223;
#else
#if defined RC && (RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE)
const float entityShadowDistanceMul = 0.9334;
#else
const float entityShadowDistanceMul = 0.6667;
#endif
#endif

#if defined RC && defined RC_COLORED_LIGHT && RC_BLOCK_SHADOWS > 0 && defined RC_ROUND_LIGHT
#define RC_ROUND_ACTIVE 1
#else
#define RC_ROUND_ACTIVE 0
#endif

#if defined RC && defined RC_FINE_VOXELS && defined RC_COLORED_LIGHT && RC_BLOCK_SHADOWS > 0
#define RC_FINE_ACTIVE 1
#else
#define RC_FINE_ACTIVE 0
#endif

#if defined RC && !defined RCPG_PATH_TRACED && defined RC_COLORED_LIGHT && RC_DEBUG != 2 && RC_DEBUG != 7
#define RC_BLOCK_PASS
#endif

#if defined FLOOD_LIGHT && !defined RC
#define FLOOD_ONLY
#endif
#if defined RC || defined FLOOD_ONLY
#define VOXELS_ACTIVE
#endif
#if (defined RC && defined RC_COLORED_LIGHT) || defined FLOOD_ONLY
#define FLOOD_ACTIVE
#endif
#if defined RC && defined RC_COLORED_LIGHT && RC_BLOCK_SHADOWS > 0
#define FLOOD_SOURCES
#endif
#if defined FLOOD_ONLY || (!defined RC && (defined RC_HANDHELD_LIGHT || LIGHT_FLICKER > 0))
#define FORWARD_BLOCK_LIGHT
#endif

#if defined DESERT_DUST && DESERT_DUST_PUFFS > 0 && (defined RC || defined SHADOWS)
#define DUST_PUFFS
#endif
#if defined DUST_PUFFS || (!defined RC && defined SHADOWS && defined BIOME_MOTES)
#define GROUND_MAP_ACTIVE 1
#else
#define GROUND_MAP_ACTIVE 0
#endif

#if defined WEATHER_SANDSTORM && (defined AIR_FROXELS || !defined ATMOSPHERE_VOLUMETRIC)
#define STORM_PASS
#endif
#if (defined BIOME_MOTES || defined ATMOSPHERE_CAVE_DUST) && (defined AIR_FROXELS || !defined ATMOSPHERE_VOLUMETRIC)
#define MOTES_COMPUTE
#endif
#if defined STORM_PASS || defined MOTES_COMPUTE
#define OVERLAY_PASS
#endif
#if defined HDR && CLOUD_STYLE > 0 && !defined TFX_PLAIN
#define SCENE_CLOUDS_COMPUTE
#endif
#if defined HDR && (defined AIR_FROXELS || !defined ATMOSPHERE_VOLUMETRIC) && (defined DUST_PUFFS || defined WEATHER_SANDSTORM || defined WEATHER_BLIZZARD)
#define WEATHER_FX_COMPUTE
#endif
#if defined WORLD_SHAFTS && defined SHADOWS
#if WORLD_SHAFT_MODE == 0 && defined ATMOSPHERE_VOLUMETRIC
#define SHAFTS_IN_AIR
#ifdef AIR_FROXELS
#define SHAFTS_FROXELS
#endif
#else
#define SHAFTS_HALF_RES
#endif
#if defined RC && defined DUST_PUFFS && defined ATMOSPHERE_VOLUMETRIC && defined AIR_FROXELS
#define SHAFTS_TRANSIENT
#endif
#endif
#if defined DESERT_DUST && DESERT_DUST_DRIFT > 0
#define SAND_DRIFT
#endif

#if RC_DIRECTIONS == 2
#define RC_TEXEL_GROUPS_X 64
#else
#define RC_TEXEL_GROUPS_X 32
#endif

#if WATER_STYLE >= 2 || (WATER_STYLE == 1 && defined WATER_WAKES)
#define SHORE_MAP_ACTIVE
#endif

#if defined SHORE_MAP_ACTIVE && defined RC
#define SHORE_SHADOW_SOURCE 1
#elif defined SHORE_MAP_ACTIVE && defined SHADOWS
#define SHORE_SHADOW_SOURCE 2
#else
#define SHORE_SHADOW_SOURCE 0
#endif

#if GROUND_MAP_ACTIVE == 1 || (SHORE_SHADOW_SOURCE == 2 && WATER_STYLE >= 2)
#define GROUND_HEIGHT_WRITE
#endif
#if defined GROUND_HEIGHT_WRITE || SHORE_SHADOW_SOURCE == 2
#define GROUND_MAP_WRITE 1
#else
#define GROUND_MAP_WRITE 0
#endif

#ifndef RC
#if defined FLOOD_ONLY && RC_LIGHT_RANGE >= 32 && SHADOW_DISTANCE >= 64
const float voxelDistance = 48.0;
#elif defined FLOOD_ONLY && RC_LIGHT_RANGE >= 32 && SHADOW_DISTANCE == 48
const float voxelDistance = 40.0;
#elif SUN_SEASONS > 0 || defined FLOOD_ONLY || GROUND_MAP_WRITE == 1
const float voxelDistance = 32.0;
#else
const float voxelDistance = 0.0;
#endif
#elif RC_LIGHT_RANGE >= 64 && SHADOW_DISTANCE >= 64
#if SHADOW_DISTANCE == 64
const float voxelDistance = 51.2;
#elif SHADOW_DISTANCE == 96
const float voxelDistance = 54.8556;
#else
const float voxelDistance = 56.8889;
#endif
#elif RC_LIGHT_RANGE >= 32 && SHADOW_DISTANCE >= 64
#if SHADOW_DISTANCE == 64
const float voxelDistance = 38.4;
#elif SHADOW_DISTANCE == 96
const float voxelDistance = 41.1417;
#else
const float voxelDistance = 42.6667;
#endif
#elif RC_LIGHT_RANGE >= 32 && SHADOW_DISTANCE == 48
#if RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE
const float voxelDistance = 40.0;
#else
const float voxelDistance = 29.9986;
#endif
#elif SHADOW_DISTANCE == 48
#if RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE
const float voxelDistance = 32.0;
#else
const float voxelDistance = 23.9989;
#endif
#elif SHADOW_DISTANCE == 64
const float voxelDistance = 25.6;
#elif SHADOW_DISTANCE == 96
const float voxelDistance = 27.4278;
#elif SHADOW_DISTANCE == 128
const float voxelDistance = 28.4445;
#else
#if RC_LIGHT_RANGE >= 64 || defined RC_LIGHT_CACHE
const float voxelDistance = 29.8667;
#else
const float voxelDistance = 21.3334;
#endif
#endif

#if SHORE_SHADOW_SOURCE > 0
const float SHORE_SHADOW_REACH = min(voxelDistance * shadowDistanceRenderMul, 64.0);
#endif

#ifdef RC_ROUND_LIGHT
#endif
#ifdef RC_FINE_VOXELS
#endif
#ifdef FLOOD_LIGHT
#endif
#ifdef RCPG_DENOISE
#endif
#ifdef CLOUD_SECOND_LAYER
#endif
#ifdef WORLD_SHAFTS
#endif
#ifdef ENTITY_SHADOWS_PLAYER
#endif
#ifdef DESERT_DUST
#endif

#endif
