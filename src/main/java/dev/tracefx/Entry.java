package dev.tracefx;

import net.minecraftforge.api.distmarker.Dist;
import net.minecraftforge.fml.common.Mod;
import net.minecraftforge.fml.javafmlmod.FMLJavaModLoadingContext;
import net.minecraftforge.fml.loading.FMLEnvironment;

/** On a server the mod does nothing, and must not touch the classes of the client. */
@Mod("eomcraft_atmosphere")
public final class Entry {
    public Entry() {
        if (FMLEnvironment.dist == Dist.CLIENT) {
            TraceFX.start(FMLJavaModLoadingContext.get().getModEventBus());
        }
    }
}
