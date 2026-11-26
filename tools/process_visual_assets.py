"""Prepare reproducible visual assets without modifying source artwork."""

from pathlib import Path
from collections import deque

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets" / "sprites"
UI_SOURCE = ROOT / "assets" / "ui"
OUTPUT = ROOT / "assets" / "processed"
ALPHA_THRESHOLD = 16
MENU_ALPHA_THRESHOLD = 144


def clean_alpha(image: Image.Image) -> Image.Image:
    image = image.convert("RGBA")
    pixels = list(image.getdata())
    cleaned = [
        (0, 0, 0, 0) if alpha < ALPHA_THRESHOLD else (red, green, blue, alpha)
        for red, green, blue, alpha in pixels
    ]
    image.putdata(cleaned)
    return image


def save_nearest(image: Image.Image, size: tuple[int, int], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize(size, Image.Resampling.NEAREST).save(path, optimize=True)


def trim_alpha(image: Image.Image, padding: int = 0) -> Image.Image:
    """Trim transparent presentation space without inspecting RGB colors."""
    alpha = image.getchannel("A")
    bounds = alpha.getbbox()
    if bounds is None:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0))
    left = max(bounds[0] - padding, 0)
    top = max(bounds[1] - padding, 0)
    right = min(bounds[2] + padding, image.width)
    bottom = min(bounds[3] + padding, image.height)
    return image.crop((left, top, right, bottom))


def clean_component(image: Image.Image, threshold: int) -> Image.Image:
    """Clear low-alpha presentation matte; never use an RGB color key."""
    rgba = image.convert("RGBA")
    pixels = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            red, green, blue, alpha = pixels[x, y]
            if alpha < threshold:
                pixels[x, y] = (0, 0, 0, 0)
    return trim_alpha(rgba, 2)


def contain_nearest(image: Image.Image, size: tuple[int, int], path: Path) -> None:
    """Fit on one stable transparent canvas so button states never jump."""
    target_width, target_height = size
    scale = min(target_width / image.width, target_height / image.height)
    resized_size = (
        max(1, round(image.width * scale)),
        max(1, round(image.height * scale)),
    )
    resized = image.resize(resized_size, Image.Resampling.NEAREST)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.alpha_composite(
        resized,
        ((target_width - resized.width) // 2, (target_height - resized.height) // 2),
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path, optimize=True)


def derive_ui_state(image: Image.Image, mode: str) -> Image.Image:
    """Derive missing authored states while preserving embedded labels."""
    result = image.copy().convert("RGBA")
    pixels = result.load()
    for y in range(result.height):
        for x in range(result.width):
            red, green, blue, alpha = pixels[x, y]
            if alpha == 0:
                continue
            if mode == "pressed":
                pixels[x, y] = (int(red * 0.72), int(green * 0.72), int(blue * 0.72), alpha)
            elif mode in ("hover", "focus"):
                # Tint dark navy interiors olive; keep cream text and metal intact.
                if max(red, green, blue) < 125 and blue >= red * 0.75:
                    pixels[x, y] = (
                        min(255, int(red * 0.65 + 32)),
                        min(255, int(green * 0.72 + 48)),
                        min(255, int(blue * 0.42 + 8)),
                        alpha,
                    )
                elif mode == "focus" and red > 145 and green > 95 and blue < 95:
                    pixels[x, y] = (255, min(255, int(green * 1.25)), blue, alpha)
    return result


def mirrored_periodic_tile(patch: Image.Image) -> Image.Image:
    """Mirror one clean patch on both axes so opposite borders match exactly."""
    patch = patch.convert("RGBA")
    top = Image.new("RGBA", (patch.width * 2, patch.height))
    top.paste(patch, (0, 0))
    top.paste(patch.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (patch.width, 0))
    tile = Image.new("RGBA", (top.width, top.height * 2))
    tile.paste(top, (0, 0))
    tile.paste(top.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, top.height))
    return tile


def assert_periodic(image: Image.Image, label: str) -> None:
    """Fail processing if a base texture cannot repeat without a pixel seam."""
    rgba = image.convert("RGBA")
    assert list(rgba.crop((0, 0, 1, rgba.height)).getdata()) == list(
        rgba.crop((rgba.width - 1, 0, rgba.width, rgba.height)).getdata()
    ), f"{label}: left/right borders differ"
    assert list(rgba.crop((0, 0, rgba.width, 1)).getdata()) == list(
        rgba.crop((0, rgba.height - 1, rgba.width, rgba.height)).getdata()
    ), f"{label}: top/bottom borders differ"


def assert_horizontal_periodic(image: Image.Image, label: str) -> None:
    rgba = image.convert("RGBA")
    assert list(rgba.crop((0, 0, 1, rgba.height)).getdata()) == list(
        rgba.crop((rgba.width - 1, 0, rgba.width, rgba.height)).getdata()
    ), f"{label}: longitudinal borders differ"


def remove_connected_presentation_background(image: Image.Image) -> Image.Image:
    """Remove only dark presentation pixels connected to the crop boundary."""
    rgba = image.convert("RGBA")
    pixels = rgba.load()
    width, height = rgba.size
    pending: deque[tuple[int, int]] = deque()
    visited: set[tuple[int, int]] = set()
    for x in range(width):
        pending.append((x, 0))
        pending.append((x, height - 1))
    for y in range(height):
        pending.append((0, y))
        pending.append((width - 1, y))
    while pending:
        x, y = pending.popleft()
        if (x, y) in visited:
            continue
        visited.add((x, y))
        red, green, blue, _alpha = pixels[x, y]
        if max(red, green, blue) > 20:
            continue
        pixels[x, y] = (0, 0, 0, 0)
        for neighbor in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= neighbor[0] < width and 0 <= neighbor[1] < height:
                pending.append(neighbor)
    return clean_alpha(rgba)


def save_repeat_preview(tile: Image.Image, path: Path) -> None:
    preview = Image.new("RGBA", (tile.width * 4, tile.height * 4))
    for y in range(4):
        for x in range(4):
            preview.paste(tile, (x * tile.width, y * tile.height))
    path.parent.mkdir(parents=True, exist_ok=True)
    preview.save(path, optimize=True)


def process_player() -> None:
    source = Image.open(SOURCE / "player.png").convert("RGBA")
    names = ("bank_left", "idle", "bank_right")
    for index, name in enumerate(names):
        cell = source.crop((index * 724, 0, (index + 1) * 724, 724))
        # One common crop keeps the aircraft center and banking displacement stable.
        frame = clean_alpha(cell.crop((120, 76, 604, 620)))
        save_nearest(frame, (64, 72), OUTPUT / "player" / f"player_{name}.png")


def process_shot() -> None:
    source = Image.open(SOURCE / "shot.png").convert("RGBA")
    # Frames are not equally centered; align their luminous tips on the right edge.
    right_edges = (530, 989, 1449, 1946)
    for index, right in enumerate(right_edges):
        frame = clean_alpha(source.crop((right - 400, 245, right, 445)))
        horizontal = frame.resize((24, 12), Image.Resampling.NEAREST)
        vertical = horizontal.transpose(Image.Transpose.ROTATE_90)
        vertical.save(OUTPUT / "shot" / f"shot_{index}.png", optimize=True)


def process_explosion() -> None:
    source = Image.open(SOURCE / "explosion.png").convert("RGBA")
    x_edges = (0, 444, 887, 1330, 1774)
    y_edges = (0, 444, 887)
    for row in range(2):
        for column in range(4):
            cell = clean_alpha(source.crop((
                x_edges[column], y_edges[row], x_edges[column + 1], y_edges[row + 1]
            )))
            canvas = Image.new("RGBA", (444, 444), (0, 0, 0, 0))
            canvas.alpha_composite(cell, ((444 - cell.width) // 2, (444 - cell.height) // 2))
            index = row * 4 + column
            save_nearest(canvas, (128, 128), OUTPUT / "explosion" / f"explosion_{index}.png")


def process_boat() -> None:
    source = Image.open(SOURCE / "boat.png").convert("RGBA")
    names = ("left", "right")
    for index, name in enumerate(names):
        cell = source.crop((index * 887, 0, (index + 1) * 887, 887))
        # Symmetric crop around the sheet center keeps hull and wake mirrored.
        frame = clean_alpha(cell.crop((43, 250, 844, 650)))
        save_nearest(frame, (80, 40), OUTPUT / "boat" / f"boat_{name}.png")


def process_helicopter() -> None:
    source = Image.open(SOURCE / "helicopter.png").convert("RGBA")
    for index in range(3):
        cell = source.crop((index * 724, 0, (index + 1) * 724, 724))
        # The cell center is the stable fuselage/rotor hub, independent of blades.
        frame = clean_alpha(cell.crop((50, 120, 686, 620)))
        save_nearest(frame, (72, 57), OUTPUT / "helicopter" / f"helicopter_{index}.png")


def process_enemy_plane() -> None:
    source = Image.open(SOURCE / "plane.png").convert("RGBA")
    names = ("bank_left", "idle", "bank_right")
    for index, name in enumerate(names):
        cell = source.crop((index * 512, 0, (index + 1) * 512, 1024))
        frame = clean_alpha(cell.crop((16, 270, 496, 750)))
        save_nearest(frame, (64, 64), OUTPUT / "enemy_plane" / f"enemy_plane_{name}.png")


def process_fuel_station() -> None:
    source = Image.open(SOURCE / "gas.png").convert("RGBA")
    frame = clean_alpha(source.crop((80, 360, 920, 1100)))
    save_nearest(frame, (92, 81), OUTPUT / "fuel" / "fuel_station.png")


def process_terrain() -> None:
    grass_source = Image.open(SOURCE / "grass.png").convert("RGBA")
    water_source = Image.open(SOURCE / "water.png").convert("RGBA")

    # A decoration-free 96x96 patch from the first grass presentation tile.
    grass_tile = mirrored_periodic_tile(grass_source.crop((82, 88, 178, 184)))
    assert_periodic(grass_tile, "grass_base")
    grass_path = OUTPUT / "terrain" / "grass" / "grass_base.png"
    grass_path.parent.mkdir(parents=True, exist_ok=True)
    grass_tile.save(grass_path, optimize=True)

    # Four clean base-water variants form a 2x2 composition. Mirroring the whole
    # composition makes every wrapped neighborhood periodic, including samples
    # displaced by the runtime shader, while keeping the repeat period broad.
    water_bounds = (
        (30, 63, 186, 211),
        (210, 63, 366, 211),
        (390, 63, 542, 211),
        (566, 63, 712, 211),
    )
    water_samples = [
        water_source.crop(bounds).resize((156, 148), Image.Resampling.NEAREST)
        for bounds in water_bounds
    ]
    water_composition = Image.new("RGBA", (312, 296))
    for index, sample in enumerate(water_samples):
        water_composition.paste(sample, ((index % 2) * 156, (index // 2) * 148))
    water_tile = mirrored_periodic_tile(water_composition)
    assert_periodic(water_tile, "water_base")
    water_path = OUTPUT / "terrain" / "water" / "water_base.png"
    water_path.parent.mkdir(parents=True, exist_ok=True)
    water_tile.save(water_path, optimize=True)
    animation_bounds = (
        (788, 63, 956, 211),
        (979, 63, 1146, 211),
        (1169, 63, 1332, 211),
        (1355, 63, 1517, 211),
    )
    for index, bounds in enumerate(animation_bounds):
        candidate = mirrored_periodic_tile(
            water_source.crop(bounds).resize((156, 148), Image.Resampling.NEAREST)
        )
        assert_periodic(candidate, f"water_frame_{index}")
        candidate.save(
            OUTPUT / "terrain" / "water" / f"water_frame_{index}.png",
            optimize=True,
        )

    # Straight source border: grass -> soil/rocks -> foam -> water. Mirroring
    # the longitudinal half makes it periodic before producing both bank sides.
    border_half = water_source.crop((26, 274, 97, 416)).convert("RGBA")
    border_horizontal = Image.new("RGBA", (142, 142))
    border_horizontal.paste(border_half, (0, 0))
    border_horizontal.paste(
        border_half.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (71, 0)
    )
    border_horizontal = border_horizontal.resize((128, 32), Image.Resampling.NEAREST)
    assert_horizontal_periodic(border_horizontal, "shoreline_horizontal")
    shoreline_dir = OUTPUT / "terrain" / "shoreline"
    shoreline_dir.mkdir(parents=True, exist_ok=True)
    border_horizontal.save(shoreline_dir / "shoreline_horizontal.png", optimize=True)
    border_horizontal.transpose(Image.Transpose.ROTATE_90).save(
        shoreline_dir / "shoreline_left.png", optimize=True
    )
    border_horizontal.transpose(Image.Transpose.ROTATE_270).save(
        shoreline_dir / "shoreline_right.png", optimize=True
    )

    decoration_specs = {
        "shrub": ((194, 830, 294, 985), (42, 64), "vegetation"),
        "rock": ((304, 824, 442, 962), (52, 52), "decorations"),
        "grass_tuft": ((450, 842, 558, 966), (42, 48), "vegetation"),
        "flowers": ((668, 846, 786, 966), (44, 44), "vegetation"),
    }
    vegetation_dir = OUTPUT / "terrain" / "vegetation"
    vegetation_dir.mkdir(parents=True, exist_ok=True)
    decorations_dir = OUTPUT / "terrain" / "decorations"
    decorations_dir.mkdir(parents=True, exist_ok=True)
    for name, (crop, size, category) in decoration_specs.items():
        decoration = remove_connected_presentation_background(grass_source.crop(crop))
        output_dir = vegetation_dir if category == "vegetation" else decorations_dir
        save_nearest(decoration, size, output_dir / f"{name}.png")
    save_repeat_preview(grass_tile, ROOT / "tests" / "terrain_grass_repeat_4x4.png")
    save_repeat_preview(water_tile, ROOT / "tests" / "terrain_water_repeat_4x4.png")


def remove_bridge_water(image: Image.Image) -> Image.Image:
    """Remove only blue/cyan water from a bridge crop, retaining nearby foam."""
    bridge = clean_alpha(image)
    pixels = bridge.load()
    for y in range(bridge.height):
        for x in range(bridge.width):
            red, green, blue, alpha = pixels[x, y]
            if alpha == 0:
                continue
            blue_water = blue > 45 and blue > red * 1.22 and blue > green * 1.02
            cyan_water = green > 85 and blue > 110 and blue > red * 1.3
            if blue_water or cyan_water:
                pixels[x, y] = (0, 0, 0, 0)
    return bridge


def remove_center_foam(image: Image.Image) -> Image.Image:
    """The repeated span keeps structure only; foam remains at end supports."""
    center = image.copy()
    pixels = center.load()
    for y in range(270, center.height):
        for x in range(center.width):
            red, green, blue, alpha = pixels[x, y]
            if alpha > 0 and min(red, green, blue) > 115:
                pixels[x, y] = (0, 0, 0, 0)
    return center


def process_bridge() -> None:
    source = Image.open(SOURCE / "bridge.png").convert("RGBA")
    # The art centers advance by ~528 px rather than four exact 543 px cells.
    # These origins place all useful structures in the same 488x360 window.
    state_names = ("intact", "cracked", "partial", "destroyed")
    state_origins = (31, 559, 1087, 1615)
    states: dict[str, Image.Image] = {}
    bridge_dir = OUTPUT / "bridge"
    bridge_dir.mkdir(parents=True, exist_ok=True)
    for name, origin in zip(state_names, state_origins):
        state = remove_bridge_water(source.crop((origin + 20, 180, origin + 508, 540)))
        states[name] = state
        save_nearest(state, (152, 112), bridge_dir / f"bridge_state_{name}.png")

    intact = states["intact"]
    left_intact = intact.crop((0, 0, 200, 360))
    center_intact = remove_center_foam(intact.crop((200, 0, 288, 360)))
    right_intact = intact.crop((288, 0, 488, 360))
    save_nearest(left_intact, (62, 112), bridge_dir / "bridge_left_intact.png")
    save_nearest(center_intact, (27, 112), bridge_dir / "bridge_center_intact.png")
    save_nearest(right_intact, (62, 112), bridge_dir / "bridge_right_intact.png")

    destroyed = states["destroyed"]
    left_destroyed = destroyed.crop((0, 0, 235, 360))
    right_destroyed = destroyed.crop((253, 0, 488, 360))
    save_nearest(left_destroyed, (73, 112), bridge_dir / "bridge_left_destroyed.png")
    save_nearest(right_destroyed, (73, 112), bridge_dir / "bridge_right_destroyed.png")

    # Reproducible visual proof that the center repeats without stretching.
    preview_left = left_intact.resize((62, 112), Image.Resampling.NEAREST)
    preview_center = center_intact.resize((27, 112), Image.Resampling.NEAREST)
    preview_right = right_intact.resize((62, 112), Image.Resampling.NEAREST)
    preview = Image.new("RGBA", (62 + 27 * 8 + 62, 112), (0, 0, 0, 0))
    preview.alpha_composite(preview_left, (0, 0))
    for index in range(8):
        preview.alpha_composite(preview_center, (62 + index * 27, 0))
    preview.alpha_composite(preview_right, (62 + 27 * 8, 0))
    preview.save(ROOT / "tests" / "bridge_center_repeat_preview.png", optimize=True)


def make_blank_button(image: Image.Image) -> Image.Image:
    """Remove illustrative lettering while preserving each authored button state."""
    button = clean_alpha(image)
    pixels = button.load()
    left = 40
    right = button.width - 40
    top = 27
    bottom = button.height - 27
    for y in range(top, bottom):
        candidates: list[tuple[int, int, int, int]] = []
        for x in range(left, right):
            red, green, blue, alpha = pixels[x, y]
            if alpha >= ALPHA_THRESHOLD and red < 85 and green < 105 and blue < 125:
                candidates.append((red, green, blue, alpha))
        if not candidates:
            continue
        candidates.sort(key=lambda color: color[0] + color[1] + color[2])
        sample = candidates[len(candidates) // 2]
        for x in range(left, right):
            pixels[x, y] = sample
    return button


def make_empty_level_badge(image: Image.Image) -> Image.Image:
    """Clear the fixed level example from the badge without touching its border."""
    badge = clean_alpha(image)
    pixels = badge.load()
    for y in range(10, min(132, badge.height)):
        candidates: list[tuple[int, int, int, int]] = []
        for x in range(82, min(155, badge.width)):
            red, green, blue, alpha = pixels[x, y]
            if alpha >= ALPHA_THRESHOLD and max(red, green, blue) < 105:
                candidates.append((red, green, blue, alpha))
        if not candidates:
            continue
        candidates.sort(key=lambda color: color[0] + color[1] + color[2])
        sample = candidates[len(candidates) // 2]
        for x in range(72, min(166, badge.width)):
            red, green, blue, alpha = pixels[x, y]
            if alpha >= ALPHA_THRESHOLD:
                pixels[x, y] = sample
    return badge


def make_fuel_fill(image: Image.Image) -> Image.Image:
    """Keep the authored bar highlights as a white mask suitable for tinting."""
    fill = clean_alpha(image)
    pixels = fill.load()
    for y in range(fill.height):
        for x in range(fill.width):
            red, green, blue, alpha = pixels[x, y]
            green_pixel = green > 75 and green > red * 1.15 and green > blue * 1.05
            if alpha < ALPHA_THRESHOLD or not green_pixel:
                pixels[x, y] = (0, 0, 0, 0)
                continue
            lightness = max(150, min(255, int((red + green + blue) / 2)))
            pixels[x, y] = (lightness, lightness, lightness, alpha)
    return fill


def process_ui() -> None:
    hud = Image.open(SOURCE / "hud.png").convert("RGBA")
    game_over = Image.open(SOURCE / "gameover.png").convert("RGBA")
    ui_dir = OUTPUT / "ui"

    # Empty authored panels contain no illustrative values and are NinePatch-safe.
    generic_panel = clean_alpha(hud.crop((57, 237, 545, 757)))
    save_nearest(generic_panel, (244, 260), ui_dir / "panels" / "generic_panel.png")
    game_over_panel = clean_alpha(game_over.crop((860, 26, 1398, 476)))
    save_nearest(game_over_panel, (538, 450), ui_dir / "panels" / "game_over_panel.png")

    fuel_frame = clean_alpha(hud.crop((774, 313, 1354, 359)))
    fuel_fill = make_fuel_fill(hud.crop((774, 489, 1354, 535)))
    save_nearest(fuel_frame, (360, 29), ui_dir / "bars" / "fuel_frame.png")
    save_nearest(fuel_fill, (360, 29), ui_dir / "bars" / "fuel_fill.png")

    icons = {
        "fuel": ((620, 256, 716, 361), (55, 60)),
        "plane": ((588, 608, 712, 748), (53, 60)),
    }
    for name, (bounds, size) in icons.items():
        save_nearest(clean_alpha(hud.crop(bounds)), size, ui_dir / "icons" / f"{name}.png")
    level_badge = make_empty_level_badge(hud.crop((743, 616, 980, 759)))
    save_nearest(level_badge, (166, 100), ui_dir / "icons" / "level_badge_empty.png")

    button_states = {
        "normal": (51, 529, 463, 646),
        "hover": (51, 663, 464, 769),
        "pressed": (51, 781, 462, 882),
    }
    for name, bounds in button_states.items():
        blank = make_blank_button(game_over.crop(bounds))
        save_nearest(blank, (420, 112), ui_dir / "buttons" / f"button_{name}.png")

    banners = {
        "checkpoint": (hud, (67, 800, 728, 1025), (496, 169)),
        "extra_life": (hud, (772, 800, 1383, 1025), (458, 169)),
        "new_record": (game_over, (858, 680, 1400, 865), (488, 167)),
        "pause": (game_over, (853, 487, 1398, 667), (491, 162)),
    }
    for name, (source, bounds, size) in banners.items():
        save_nearest(clean_alpha(source.crop(bounds)), size, ui_dir / "banners" / f"{name}.png")

    decorations = {
        "separator_long": (hud, (1003, 623, 1205, 658), (162, 28)),
        "separator_short": (hud, (1006, 706, 1205, 730), (162, 20)),
        "corner_top_left": (hud, (1247, 612, 1303, 668), (48, 48)),
        "corner_top_right": (hud, (1339, 613, 1395, 668), (48, 48)),
        "corner_bottom_left": (hud, (1247, 694, 1303, 749), (48, 48)),
        "corner_bottom_right": (hud, (1338, 694, 1395, 749), (48, 48)),
    }
    for name, (source, bounds, size) in decorations.items():
        save_nearest(clean_alpha(source.crop(bounds)), size, ui_dir / "decorations" / f"{name}.png")


def process_menu_ui() -> None:
    """Extract irregular AI-authored menu components on normalized canvases."""
    initial = Image.open(UI_SOURCE / "initial.png").convert("RGBA")
    config = Image.open(UI_SOURCE / "config.png").convert("RGBA")
    menu_dir = OUTPUT / "ui" / "menu"
    settings_dir = OUTPUT / "ui" / "settings"
    shared_dir = OUTPUT / "ui" / "shared"

    def initial_component(bounds: tuple[int, int, int, int]) -> Image.Image:
        return clean_component(initial.crop(bounds), MENU_ALPHA_THRESHOLD)

    def config_component(bounds: tuple[int, int, int, int]) -> Image.Image:
        return clean_component(config.crop(bounds), 80)

    contain_nearest(initial_component((8, 6, 646, 356)), (760, 418), menu_dir / "logo.png")

    start_bounds = {
        "normal": (660, 15, 1064, 113),
        "hover": (660, 116, 1064, 215),
        "pressed": (660, 218, 1064, 317),
        "focus": (660, 319, 1064, 420),
    }
    settings_bounds = {
        "normal": (1094, 15, 1522, 113),
        "hover": (1094, 116, 1522, 215),
        "pressed": (1094, 218, 1522, 317),
        "focus": (1094, 319, 1522, 420),
    }
    for name, bounds in start_bounds.items():
        contain_nearest(initial_component(bounds), (500, 105), menu_dir / f"start_{name}.png")
    for name, bounds in settings_bounds.items():
        contain_nearest(initial_component(bounds), (500, 105), menu_dir / f"settings_{name}.png")

    back_normal = initial_component((748, 442, 1100, 539))
    back_hover = initial_component((1152, 442, 1523, 539))
    back_states = {
        "normal": back_normal,
        "hover": back_hover,
        "pressed": derive_ui_state(back_normal, "pressed"),
        "focus": derive_ui_state(back_hover, "focus"),
    }
    for name, image in back_states.items():
        contain_nearest(image, (360, 92), menu_dir / f"back_{name}.png")

    panel = initial_component((10, 548, 631, 871))
    panel_path = settings_dir / "panel.png"
    panel_path.parent.mkdir(parents=True, exist_ok=True)
    panel.save(panel_path, optimize=True)
    contain_nearest(config_component((16, 12, 1205, 200)), (760, 120), settings_dir / "header.png")
    contain_nearest(config_component((1215, 42, 1765, 190)), (420, 105), settings_dir / "audio_header.png")

    icons = {
        "volume_icon": (28, 224, 244, 437),
        "shoot_icon": (258, 224, 478, 437),
        "alert_icon": (488, 224, 708, 437),
    }
    for name, bounds in icons.items():
        contain_nearest(config_component(bounds), (82, 82), settings_dir / f"{name}.png")

    unmute = config_component((738, 225, 925, 425))
    mute = config_component((938, 225, 1125, 425))
    for prefix, image in (("unmute", unmute), ("mute", mute)):
        for state, state_image in {
            "normal": image,
            "hover": derive_ui_state(image, "hover"),
            "pressed": derive_ui_state(image, "pressed"),
            "focus": derive_ui_state(image, "focus"),
        }.items():
            contain_nearest(state_image, (72, 72), settings_dir / f"{prefix}_{state}.png")

    contain_nearest(config_component((43, 451, 640, 532)), (520, 52), settings_dir / "slider_track.png")
    contain_nearest(config_component((1316, 555, 1434, 632)), (96, 44), settings_dir / "slider_fill.png")
    thumb_bounds = {
        "normal": (1314, 422, 1420, 545),
        "hover": (1418, 422, 1527, 545),
        "pressed": (1520, 422, 1625, 545),
    }
    for name, bounds in thumb_bounds.items():
        contain_nearest(config_component(bounds), (44, 62), settings_dir / f"slider_thumb_{name}.png")

    restore_normal = config_component((16, 710, 716, 870))
    for name, image in {
        "normal": restore_normal,
        "hover": derive_ui_state(restore_normal, "hover"),
        "pressed": derive_ui_state(restore_normal, "pressed"),
        "focus": derive_ui_state(restore_normal, "focus"),
    }.items():
        contain_nearest(image, (500, 105), settings_dir / f"restore_{name}.png")

    blank_bounds = {
        "normal": (1306, 636, 1765, 716),
        "hover": (1306, 710, 1765, 795),
        "pressed": (1306, 792, 1765, 882),
    }
    for name, bounds in blank_bounds.items():
        contain_nearest(config_component(bounds), (500, 92), shared_dir / f"button_{name}.png")
    contain_nearest(
        derive_ui_state(config_component(blank_bounds["hover"]), "focus"),
        (500, 92),
        shared_dir / "button_focus.png",
    )
    contain_nearest(config_component(blank_bounds["normal"]), (500, 92), settings_dir / "row_panel.png")
    contain_nearest(initial_component((432, 900, 681, 962)), (300, 50), shared_dir / "metal_separator.png")

    corner_bounds = {
        "top_left": (18, 899, 116, 1019),
        "top_right": (216, 899, 319, 1019),
        "bottom_left": (116, 899, 211, 1019),
        "bottom_right": (319, 899, 417, 1019),
    }
    for name, bounds in corner_bounds.items():
        contain_nearest(initial_component(bounds), (64, 64), shared_dir / f"corner_{name}.png")


if __name__ == "__main__":
    (OUTPUT / "shot").mkdir(parents=True, exist_ok=True)
    process_player()
    process_shot()
    process_explosion()
    process_boat()
    process_helicopter()
    process_enemy_plane()
    process_fuel_station()
    process_terrain()
    process_bridge()
    process_ui()
    process_menu_ui()
    print("Processed visual assets into", OUTPUT)
