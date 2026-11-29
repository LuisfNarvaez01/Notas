"""Generate Hilva launcher icons for Android (mipmap PNGs) and Windows (.ico)."""

from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

ANDROID_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

ICO_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def cubic_bezier(p0, p1, p2, p3, steps=240):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = (mt**3) * p0[0] + 3 * (mt**2) * t * p1[0] + 3 * mt * (t**2) * p2[0] + (t**3) * p3[0]
        y = (mt**3) * p0[1] + 3 * (mt**2) * t * p1[1] + 3 * mt * (t**2) * p2[1] + (t**3) * p3[1]
        pts.append((x, y))
    return pts


def draw_smooth_stroke(draw: ImageDraw.ImageDraw, pts, width: float, color):
    r = width / 2.0
    for x, y in pts:
        draw.ellipse((x - r, y - r, x + r, y + r), fill=color)


def lerp_color(c1, c2, t: float):
    return tuple(int(round(c1[i] + (c2[i] - c1[i]) * t)) for i in range(len(c1)))


def render_icon(size: int, rounded: bool = True) -> Image.Image:
    scale = 4
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))

    grad = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = grad.load()
    c_start = (24, 34, 74, 255)
    c_end = (47, 70, 184, 255)
    denom = max(1, 2 * (s - 1))
    for y in range(s):
        for x in range(s):
            t = (x + y) / denom
            px[x, y] = lerp_color(c_start, c_end, t)

    if rounded:
        mask = Image.new("L", (s, s), 0)
        mdraw = ImageDraw.Draw(mask)
        radius = int(round(s * 0.23))
        mdraw.rounded_rectangle((0, 0, s - 1, s - 1), radius=radius, fill=255)
        img.paste(grad, (0, 0), mask)

        overlay = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        odraw = ImageDraw.Draw(overlay)
        border_w = max(2, int(round(s * 0.018)))
        odraw.rounded_rectangle(
            (border_w // 2, border_w // 2, s - 1 - border_w // 2, s - 1 - border_w // 2),
            radius=radius,
            outline=(255, 255, 255, 48),
            width=border_w,
        )
        img = Image.alpha_composite(img, overlay)
    else:
        img = grad

    fg = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(fg)

    stroke_w = s * 0.105
    stroke_color = (248, 250, 255, 255)
    left_x = s * 0.29
    right_x = s * 0.71
    top_y = s * 0.24
    bot_y = s * 0.76
    low_y = s * 0.62
    high_y = s * 0.38

    draw_smooth_stroke(
        draw,
        [(left_x, top_y + (bot_y - top_y) * i / 120) for i in range(121)],
        stroke_w,
        stroke_color,
    )
    draw_smooth_stroke(
        draw,
        [(right_x, top_y + (bot_y - top_y) * i / 120) for i in range(121)],
        stroke_w,
        stroke_color,
    )
    curve = cubic_bezier(
        (left_x, low_y),
        (s * 0.46, low_y),
        (s * 0.54, high_y),
        (right_x, high_y),
    )
    draw_smooth_stroke(draw, curve, stroke_w, stroke_color)

    node_r = s * 0.068
    draw.ellipse(
        (right_x - node_r, high_y - node_r, right_x + node_r, high_y + node_r),
        fill=(125, 211, 252, 255),
    )

    img = Image.alpha_composite(img, fg)
    return img.resize((size, size), Image.Resampling.LANCZOS)


def main():
    res_dir = ROOT / "android" / "app" / "src" / "main" / "res"
    for folder, px_size in ANDROID_SIZES.items():
        out = res_dir / folder / "ic_launcher.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        render_icon(px_size, rounded=True).save(out, format="PNG")
        print(f"Wrote {out} ({px_size}x{px_size})")

    ico_path = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    ico_path.parent.mkdir(parents=True, exist_ok=True)
    base = render_icon(256, rounded=True)
    base.save(ico_path, format="ICO", sizes=ICO_SIZES)
    print(f"Wrote {ico_path}")


if __name__ == "__main__":
    main()
