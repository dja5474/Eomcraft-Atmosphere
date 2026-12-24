package dev.tracefx;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.components.AbstractSliderButton;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.components.CycleButton;
import net.minecraft.client.gui.components.Tooltip;
import net.minecraft.client.gui.layouts.LinearLayout;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.options.OptionsSubScreen;
import net.minecraft.network.chat.CommonComponents;
import net.minecraft.network.chat.Component;

/** The settings, in the same pages as the options of the shader pack. Changes take effect with "Apply" or on closing. */
public final class OptionsScreen extends OptionsSubScreen {
    private static Map<String, String> applied;
    private final String page;

    public OptionsScreen(Screen parent) {
        this(parent, "");
    }

    OptionsScreen(Screen parent, String page) {
        super(parent, Minecraft.getInstance().options, page.isEmpty() ? Component.translatable("eomcraft_atmosphere.settings") : OptionNames.page(page));
        this.page = page;
        if (page.isEmpty()) {
            applied = Options.snapshot();
        }
    }

    @Override
    protected void addOptions() {
        List<AbstractWidget> widgets = new ArrayList<>();
        if (page.isEmpty()) {
            widgets.add(CycleButton.onOffBuilder(Options.enabled()).create(0, 0, 150, 20, Component.translatable("eomcraft_atmosphere.enabled"),
                    (button, value) -> {
                        applied = Options.snapshot();
                        TraceFX.setEnabled(value);
                    }));
            List<String> profiles = new ArrayList<>(Options.profiles());
            String current = Options.currentProfile();
            if (current == null) {
                profiles.add(0, "");
            }
            CycleButton<String> button = CycleButton.<String>builder(name -> name.isEmpty()
                    ? Component.translatable("eomcraft_atmosphere.custom") : OptionNames.profile(name))
                    .withValues(profiles).withInitialValue(current == null ? "" : current)
                    .withTooltip(name -> name.isEmpty() ? null : tooltip("profile." + name))
                    .create(0, 0, 150, 20, Component.translatable("eomcraft_atmosphere.profile"), (self, value) -> {
                        if (!value.isEmpty()) {
                            Options.applyProfile(value);
                        }
                    });
            widgets.add(button);
            widgets.add(CycleButton.onOffBuilder(Measure.on()).withTooltip(value -> Tooltip.create(Component.translatable("eomcraft_atmosphere.measure.tip")))
                    .create(0, 0, 150, 20, Component.translatable("eomcraft_atmosphere.measure.option"), (self, value) -> {
                        if (value != Measure.on()) {
                            Measure.toggle();
                        }
                    }));
        }
        for (String entry : Options.page(page).entries()) {
            if (entry.startsWith("[")) {
                String name = entry.substring(1, entry.length() - 1);
                widgets.add(Button.builder(OptionNames.page(name).copy().append("..."),
                        button -> minecraft.setScreen(new OptionsScreen(this, name)))
                        .tooltip(tooltip("screen." + name)).build());
            } else {
                widgets.add(widget(Options.option(entry)));
            }
        }
        list.addSmall(widgets);
        if (page.isEmpty() && TraceFX.notice() != null) {
            list.addSmall(new net.minecraft.client.gui.components.StringWidget(310, 20,
                    Component.translatable(TraceFX.notice()), font), null);
        }
    }

    private static Tooltip tooltip(String key) {
        Component text = OptionNames.comment(key);
        return text == null ? null : Tooltip.create(text);
    }

    private static AbstractWidget widget(Options.Option option) {
        AbstractWidget widget;
        if (option.toggle || option.values.size() <= 4) {
            widget = CycleButton.<String>builder(value -> OptionNames.value(option, value)).withValues(option.values)
                    .withInitialValue(Options.get(option.name))
                    .create(0, 0, 150, 20, OptionNames.option(option.name), (button, value) -> Options.set(option.name, value));
        } else {
            widget = new Slider(option, value -> Options.set(option.name, value));
        }
        widget.setTooltip(tooltip("option." + option.name));
        return widget;
    }

    @Override
    protected void addFooter() {
        LinearLayout row = layout.addToFooter(LinearLayout.horizontal().spacing(8));
        row.addChild(Button.builder(Component.translatable("eomcraft_atmosphere.reset"), button -> {
            if (page.isEmpty()) {
                Options.reset();
            } else {
                for (String entry : Options.page(page).entries()) {
                    if (!entry.startsWith("[")) {
                        Options.set(entry, Options.option(entry).defaultValue);
                    }
                }
            }
            minecraft.setScreen(page.isEmpty() ? copy() : new OptionsScreen(lastScreen, page));
        }).width(98).build());
        row.addChild(Button.builder(Component.translatable("eomcraft_atmosphere.apply"), button -> applyChanges()).width(98).build());
        row.addChild(Button.builder(CommonComponents.GUI_DONE, button -> onClose()).width(98).build());
    }

    /** The first page again, without forgetting which settings are in use. */
    private OptionsScreen copy() {
        Map<String, String> before = applied;
        OptionsScreen screen = new OptionsScreen(lastScreen);
        applied = before;
        return screen;
    }

    @Override
    public void onClose() {
        if (page.isEmpty()) {
            applyChanges();
            minecraft.setScreen(lastScreen);
        } else {
            // The first page shows the profile, which may not fit any more.
            minecraft.setScreen(lastScreen instanceof OptionsScreen parent && parent.page.isEmpty() ? parent.copy() : lastScreen);
        }
    }

    private static void applyChanges() {
        Map<String, String> now = Options.snapshot();
        if (!now.equals(applied)) {
            applied = now;
            Options.save();
            TraceFX.reload();
        }
    }

    /** Snaps to the values the option allows. */
    private static final class Slider extends AbstractSliderButton {
        private final Options.Option option;
        private final Consumer<String> change;

        Slider(Options.Option option, Consumer<String> change) {
            super(0, 0, 150, 20, CommonComponents.EMPTY, position(option));
            this.option = option;
            this.change = change;
            updateMessage();
        }

        private static double position(Options.Option option) {
            return option.values.indexOf(Options.get(option.name)) / (double) (option.values.size() - 1);
        }

        private String selected() {
            return option.values.get((int) Math.round(value * (option.values.size() - 1)));
        }

        @Override
        protected void updateMessage() {
            setMessage(CommonComponents.optionNameValue(OptionNames.option(option.name), OptionNames.value(option, selected())));
        }

        @Override
        protected void applyValue() {
            change.accept(selected());
        }
    }
}
