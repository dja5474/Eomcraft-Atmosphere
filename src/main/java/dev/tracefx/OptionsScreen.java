package dev.tracefx;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphics;
import net.minecraft.client.gui.components.AbstractSliderButton;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.components.CycleButton;
import net.minecraft.client.gui.components.ContainerObjectSelectionList;
import net.minecraft.client.gui.components.Tooltip;
import net.minecraft.client.gui.components.events.GuiEventListener;
import net.minecraft.client.gui.narration.NarratableEntry;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.CommonComponents;
import net.minecraft.network.chat.Component;

/** The settings, in the same pages as the options of the shader pack. Changes take effect with "Apply" or on closing. */
public final class OptionsScreen extends Screen {
    private static Map<String, String> applied;
    private final Screen lastScreen;
    private final String page;
    private Rows list;

    public OptionsScreen(Screen parent) {
        this(parent, "");
    }

    OptionsScreen(Screen parent, String page) {
        super(page.isEmpty() ? Component.translatable("eomcraft_atmosphere.settings") : OptionNames.page(page));
        lastScreen = parent;
        this.page = page;
        if (page.isEmpty()) {
            applied = Options.snapshot();
        }
    }

    @Override
    protected void init() {
        double scroll = list == null ? 0.0 : list.getScrollAmount();
        list = addRenderableWidget(new Rows());
        addOptions();
        list.setScrollAmount(scroll);
        addFooter();
    }

    @Override
    public void render(GuiGraphics graphics, int mouseX, int mouseY, float partial) {
        renderBackground(graphics);
        super.render(graphics, mouseX, mouseY, partial);
        graphics.drawCenteredString(font, title, width / 2, 12, 0xFFFFFF);
    }

    private void addOptions() {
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
        for (int i = 0; i < widgets.size(); i += 2) {
            list.add(widgets.get(i), i + 1 < widgets.size() ? widgets.get(i + 1) : null);
        }
        if (page.isEmpty() && TraceFX.notice() != null) {
            list.add(new net.minecraft.client.gui.components.StringWidget(310, 20,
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

    private void addFooter() {
        int x = width / 2 - 155;
        int y = height - 27;
        addRenderableWidget(Button.builder(Component.translatable("eomcraft_atmosphere.reset"), button -> {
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
        }).bounds(x, y, 98, 20).build());
        addRenderableWidget(Button.builder(Component.translatable("eomcraft_atmosphere.apply"), button -> applyChanges()).bounds(x + 106, y, 98, 20).build());
        addRenderableWidget(Button.builder(CommonComponents.GUI_DONE, button -> onClose()).bounds(x + 212, y, 98, 20).build());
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

    /** Two settings side by side. */
    private final class Rows extends ContainerObjectSelectionList<Row> {
        Rows() {
            super(OptionsScreen.this.minecraft, OptionsScreen.this.width, OptionsScreen.this.height, 32, OptionsScreen.this.height - 34, 25);
        }

        void add(AbstractWidget left, AbstractWidget right) {
            addEntry(new Row(right == null ? List.of(left) : List.of(left, right)));
        }

        @Override
        public int getRowWidth() {
            return 310;
        }

        @Override
        protected int getScrollbarPosition() {
            return width / 2 + 164;
        }
    }

    private static final class Row extends ContainerObjectSelectionList.Entry<Row> {
        private final List<AbstractWidget> widgets;

        Row(List<AbstractWidget> widgets) {
            this.widgets = widgets;
        }

        @Override
        public void render(GuiGraphics graphics, int index, int top, int left, int width, int height, int mouseX, int mouseY,
                           boolean hovered, float partial) {
            for (int i = 0; i < widgets.size(); i++) {
                widgets.get(i).setPosition(left + i * 160, top);
                widgets.get(i).render(graphics, mouseX, mouseY, partial);
            }
        }

        @Override
        public List<? extends GuiEventListener> children() {
            return widgets;
        }

        @Override
        public List<? extends NarratableEntry> narratables() {
            return widgets;
        }
    }
}
