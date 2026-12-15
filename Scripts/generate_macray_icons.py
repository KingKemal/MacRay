import json
from pathlib import Path
from PIL import Image, ImageDraw

LIGHT_BG = (242, 244, 249, 255)
LIGHT_BUBBLE_1 = (59, 91, 219, 255)
LIGHT_BUBBLE_2 = (121, 80, 242, 255)

DARK_BG = (22, 24, 34, 255)
DARK_BUBBLE_1 = (116, 143, 252, 255)
DARK_BUBBLE_2 = (177, 151, 252, 255)

def make_squircle_mask(size: int, radius_ratio: float = 0.225) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    r = int(size * radius_ratio)
    draw.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, fill=255)
    return mask

def draw_bubble(draw: ImageDraw.ImageDraw, box, radius: int, fill, tail_side: str = "left"):
    x0, y0, x1, y1 = box
    draw.rounded_rectangle([x0, y0, x1, y1], radius=radius, fill=fill)
    w = x1 - x0
    h = y1 - y0
    tail_w = max(6, int(w * 0.16))
    tail_h = max(6, int(h * 0.16))
    if tail_side == "left":
        tx = x0 + int(w * 0.22)
        poly = [(tx, y1 - 2), (tx + tail_w, y1 - 2), (tx - int(tail_w * 0.3), y1 + tail_h)]
    else:
        tx = x1 - int(w * 0.22)
        poly = [(tx - tail_w, y1 - 2), (tx, y1 - 2), (tx + int(tail_w * 0.3), y1 + tail_h)]
    draw.polygon(poly, fill=fill)

def draw_swap_arrows(draw: ImageDraw.ImageDraw, cx: int, cy: int, span: int, stroke_w: int, color):
    half = span // 2
    dy = max(4, int(span * 0.18))
    head = max(4, int(span * 0.22))

    y_top = cy - dy
    draw.line([(cx - half, y_top), (cx + half, y_top)], fill=color, width=stroke_w)
    draw.line([(cx + half - head, y_top - head), (cx + half, y_top), (cx + half - head, y_top + head)], fill=color, width=stroke_w)

    y_bot = cy + dy
    draw.line([(cx - half, y_bot), (cx + half, y_bot)], fill=color, width=stroke_w)
    draw.line([(cx - half + head, y_bot - head), (cx - half, y_bot), (cx - half + head, y_bot + head)], fill=color, width=stroke_w)

def render_app_icon(size: int, dark: bool, mask_squircle: bool = True) -> Image.Image:
    scale = 2
    s = size * scale
    canvas = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    bg = DARK_BG if dark else LIGHT_BG
    b1 = DARK_BUBBLE_1 if dark else LIGHT_BUBBLE_1
    b2 = DARK_BUBBLE_2 if dark else LIGHT_BUBBLE_2

    draw.rectangle([0, 0, s - 1, s - 1], fill=bg)

    pad = int(s * 0.16)
    rad = int(s * 0.14)

    draw_bubble(draw, (pad, pad, int(s * 0.68), int(s * 0.66)), rad, b2, tail_side="left")
    draw_bubble(draw, (int(s * 0.32), int(s * 0.34), s - pad, s - int(s * 0.18)), rad, b1, tail_side="right")

    cx, cy = int(s * 0.50), int(s * 0.50)
    plate_r = max(10, int(s * 0.14))
    draw.ellipse([cx - plate_r, cy - plate_r, cx + plate_r, cy + plate_r], fill=bg)
    stroke_w = max(2, int(s * 0.022))
    draw_swap_arrows(draw, cx, cy, span=max(12, int(s * 0.16)), stroke_w=stroke_w, color=b1 if not dark else b2)

    out = canvas.resize((size, size), Image.Resampling.LANCZOS)
    if mask_squircle:
        out.putalpha(make_squircle_mask(size))
    return out

def render_menubar_template(size: int = 36) -> Image.Image:
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    fg = (0, 0, 0, 255)
    bg = (0, 0, 0, 0)

    pad = int(size * 0.12)
    rad = int(size * 0.16)
    draw_bubble(draw, (pad, pad, int(size * 0.68), int(size * 0.66)), rad, fg, tail_side="left")
    draw_bubble(draw, (int(size * 0.34), int(size * 0.34), size - pad, size - int(size * 0.16)), rad, fg, tail_side="right")

    cx, cy = size // 2, size // 2
    r = max(4, int(size * 0.13))
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=bg)
    draw_swap_arrows(draw, cx, cy, span=max(8, int(size * 0.18)), stroke_w=max(2, int(size * 0.06)), color=fg)
    return img

def write_json(path: Path, payload: dict):
    path.write_text(json.dumps(payload, indent=2), encoding="utf-8")

def generate_for_repo(repo_root: Path):
    xcassets = repo_root / "Resources" / "Assets.xcassets"

    appicon_dir = xcassets / "AppIcon.appiconset"
    appicon_dir.mkdir(parents=True, exist_ok=True)
    sizes = [16, 32, 64, 128, 256, 512, 1024]
    images_meta = []
    for sz in sizes:
        light_name = f"icon_{sz}x{sz}.png"
        dark_name = f"icon_{sz}x{sz}_dark.png"
        render_app_icon(sz, dark=False, mask_squircle=True).save(appicon_dir / light_name)
        render_app_icon(sz, dark=True, mask_squircle=True).save(appicon_dir / dark_name)
        images_meta.append({"filename": light_name, "idiom": "mac", "scale": "1x", "size": f"{sz}x{sz}", "appearances": [{"appearance": "luminosity", "value": "light"}]})
        images_meta.append({"filename": dark_name, "idiom": "mac", "scale": "1x", "size": f"{sz}x{sz}", "appearances": [{"appearance": "luminosity", "value": "dark"}]})

    render_app_icon(1024, dark=False, mask_squircle=False).save(appicon_dir / "icon_1024_ios_light.png")
    render_app_icon(1024, dark=True, mask_squircle=False).save(appicon_dir / "icon_1024_ios_dark.png")
    images_meta.append({"filename": "icon_1024_ios_light.png", "idiom": "universal", "platform": "ios", "size": "1024x1024", "appearances": [{"appearance": "luminosity", "value": "light"}]})
    images_meta.append({"filename": "icon_1024_ios_dark.png", "idiom": "universal", "platform": "ios", "size": "1024x1024", "appearances": [{"appearance": "luminosity", "value": "dark"}]})

    write_json(appicon_dir / "Contents.json", {
        "images": images_meta,
        "info": {"author": "xcode", "version": 1}
    })

    brand_dir = xcassets / "MacRayBrandIcon.imageset"
    brand_dir.mkdir(parents=True, exist_ok=True)
    render_app_icon(256, dark=False, mask_squircle=True).save(brand_dir / "MacRayBrandIconLight.png")
    render_app_icon(256, dark=True, mask_squircle=True).save(brand_dir / "MacRayBrandIconDark.png")
    write_json(brand_dir / "Contents.json", {
        "images": [
            {"filename": "MacRayBrandIconLight.png", "idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "light"}]},
            {"filename": "MacRayBrandIconDark.png", "idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "dark"}]}
        ],
        "info": {"author": "xcode", "version": 1}
    })

    kmld_dir = xcassets / "KMLDLogo.imageset"
    kmld_dir.mkdir(parents=True, exist_ok=True)
    render_app_icon(256, dark=False, mask_squircle=True).save(kmld_dir / "KMLDLogo.png")
    render_app_icon(256, dark=True, mask_squircle=True).save(kmld_dir / "KMLDLogoDark.png")
    render_menubar_template(36).save(kmld_dir / "StatusBarTranslateTemplate.png")
    write_json(kmld_dir / "Contents.json", {
        "images": [
            {"filename": "KMLDLogo.png", "idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "light"}]},
            {"filename": "KMLDLogoDark.png", "idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "dark"}]},
            {"filename": "StatusBarTranslateTemplate.png", "idiom": "universal", "scale": "2x"}
        ],
        "info": {"author": "xcode", "version": 1}
    })

if __name__ == "__main__":
    generate_for_repo(Path("/Users/kemalpasaoglu/Documents/MacRay"))
    print("Generated unified translator icons & status bar template.")
