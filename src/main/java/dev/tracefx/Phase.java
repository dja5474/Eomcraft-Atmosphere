package dev.tracefx;

/** What the game is drawing right now, for the shaders that treat it differently. */
public enum Phase {
    /** Outside the world, or the mod is off. Nothing is replaced. */
    NONE, SKY, WORLD, BLOCK_ENTITIES, TRANSLUCENT, WEATHER, HAND, SHADOW
}
