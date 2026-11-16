#!/usr/bin/env python3
"""Génère les visuels Capnia à partir de logo.jpg.

  icons/<taille>/launcher_icon.png + drawables.xml   (icône de lancement par montre)
  store/icon_500.png                                  (icône Connect IQ Store)
  store/hero_1440x720_<lang>.png                      (bannière store EN/FR/IT)
  store/screenshots/*.png                             (captures détourées, si store/raw/ existe)

Usage : python tools/gen_assets.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
LOGO = ROOT / "logo.jpg"
STORE = ROOT / "store"
BG = (33, 33, 33)
TEAL = (110, 178, 172)
ICE = (205, 232, 246)

ICON_SIZES = [30, 35, 38, 40, 54, 56, 60, 61, 62, 65, 70]
MARK_BOX = (1009, 346, 1744, 900)      # C + poumons (pixels de logo.jpg)
FULL_BOX = (937, 346, 1816, 1163)      # marque + mot-symbole

TAGLINES = {
    "en": ("Freediving & spearfishing", "dry training for your Garmin",
           "CO2 / O2 tables · contraction analysis · FRC walking apneas · running"),
    "fr": ("Apnée & chasse sous-marine", "entraînement à sec sur votre Garmin",
           "Tables CO2 / O2 · analyse des contractions · apnées FRC · running"),
    "it": ("Apnea & pesca in apnea", "allenamento a secco sul tuo Garmin",
           "Tabelle CO2 / O2 · analisi contrazioni · apnee FRC · corsa"),
}


def font(name: str, size: int) -> ImageFont.FreeTypeFont:
    for f in (name, "segoeui.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            continue
    return ImageFont.load_default()


def extract(box) -> Image.Image:
    """Découpe le logo et remplace le fond gris par de la transparence."""
    rgb = np.asarray(Image.open(LOGO).convert("RGB").crop(box)).astype(np.float32)
    dist = np.abs(rgb - np.array(BG, np.float32)).sum(axis=2)
    alpha = np.clip((dist - 12) * 255.0 / 140.0, 0, 255)
    # dé-mélange du fond pour des bords propres
    a = np.maximum(alpha[..., None] / 255.0, 1e-3)
    col = np.clip((rgb - np.array(BG, np.float32) * (1 - a)) / a, 0, 255)
    out = np.dstack([col, alpha]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def thicken(img: Image.Image, px: int) -> Image.Image:
    """Épaissit les traits (dilatation) pour rester lisible en très petite taille."""
    if px < 3:
        return img
    px |= 1
    arr = np.asarray(img).astype(np.float32)
    alpha = arr[..., 3] / 255.0
    a2 = np.asarray(img.split()[3].filter(ImageFilter.MaxFilter(px))).astype(np.float32)
    # couleur diffusée (moyenne pondérée par l'alpha) : conserve le dégradé glace -> teal
    blur = ImageFilter.GaussianBlur(px)
    den = np.asarray(Image.fromarray((alpha * 255).astype(np.uint8)).filter(blur)).astype(np.float32) + 1e-3
    chans = []
    for c in range(3):
        num = Image.fromarray((arr[..., c] * alpha).astype(np.uint8)).filter(blur)
        chans.append(np.clip(np.asarray(num).astype(np.float32) / den * 255.0, 0, 255))
    out = np.dstack(chans + [a2]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def fit(img: Image.Image, w: int, h: int) -> Image.Image:
    s = min(w / img.width, h / img.height)
    return img.resize((max(1, round(img.width * s)), max(1, round(img.height * s))), Image.LANCZOS)


def launcher_icons() -> None:
    mark = extract(MARK_BOX)
    for size in ICON_SIZES:
        # trait final visé ~1.6 px : épaisseur source ≈ 1.6 / échelle
        scale = size * 0.86 / mark.width
        src = thicken(mark, int(1.6 / scale - 10))
        icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        m = fit(src, round(size * 0.86), round(size * 0.86))
        # léger renforcement de l'opacité après réduction
        r, g, b, a = m.split()
        a = a.point(lambda v: min(255, int(v * 1.35)))
        m = Image.merge("RGBA", (r, g, b, a))
        icon.alpha_composite(m, ((size - m.width) // 2, (size - m.height) // 2))
        folder = ROOT / "icons" / str(size)
        folder.mkdir(parents=True, exist_ok=True)
        icon.save(folder / "launcher_icon.png")
        (folder / "drawables.xml").write_text(
            '<drawables>\n    <bitmap id="LauncherIcon" filename="launcher_icon.png"/>\n</drawables>\n',
            encoding="utf-8")


def store_icon() -> None:
    size = 500
    icon = Image.new("RGBA", (size, size), BG + (255,))
    full = fit(thicken(extract(FULL_BOX), 5), int(size * 0.74), int(size * 0.74))
    icon.alpha_composite(full, ((size - full.width) // 2, (size - full.height) // 2 + 4))
    icon.convert("RGB").save(STORE / "icon_500.png")


def round_screen(path: Path, d: int) -> Image.Image:
    """Capture d'écran carrée -> disque avec liseré, prêt à poser sur la bannière."""
    shot = Image.open(path).convert("RGBA").resize((d, d), Image.LANCZOS)
    mask = Image.new("L", (d * 4, d * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, d * 4 - 1, d * 4 - 1), fill=255)
    shot.putalpha(mask.resize((d, d), Image.LANCZOS))
    ring = Image.new("RGBA", (d + 24, d + 24), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.ellipse((0, 0, d + 23, d + 23), fill=(58, 62, 64, 255))
    rd.ellipse((5, 5, d + 18, d + 18), fill=(20, 20, 20, 255))
    ring.alpha_composite(shot, (12, 12))
    return ring


def hero(lang: str, screen: Path | None) -> None:
    W, H = 1440, 720
    img = Image.new("RGBA", (W, H), BG + (255,))
    # halo radial teal discret derrière le logo
    halo = Image.new("L", (W, H), 0)
    ImageDraw.Draw(halo).ellipse((80, 40, 720, 680), fill=70)
    halo = halo.filter(ImageFilter.GaussianBlur(120))
    img = Image.composite(Image.new("RGBA", (W, H), (40, 70, 72, 255)), img, halo)

    logo = fit(thicken(extract(FULL_BOX), 3), 470, 430)
    img.alpha_composite(logo, (150, (H - logo.height) // 2 - 40))

    t1, t2, t3 = TAGLINES[lang]
    d = ImageDraw.Draw(img)
    d.text((140, 590), t1, font=font("segoeuisl.ttf", 34), fill=ICE)
    d.text((140, 634), t2, font=font("segoeuil.ttf", 26), fill=TEAL)

    if screen is not None and screen.exists():
        disc = round_screen(screen, 420)
        img.alpha_composite(disc, (900, (H - disc.height) // 2 - 30))
        f = font("segoeuil.ttf", 20)
        tw = d.textlength(t3, font=f)
        d.text((900 + disc.width / 2 - tw / 2, 640), t3, font=f, fill=(170, 190, 196))
    img.convert("RGB").save(STORE / f"hero_1440x720_{lang}.png")


def screenshots() -> Path | None:
    """store/raw/*.png (captures carrées de l'écran) -> store/screenshots/ (disque détouré)."""
    raw = STORE / "raw"
    if not raw.exists():
        return None
    out = STORE / "screenshots"
    out.mkdir(exist_ok=True)
    first = None
    for p in sorted(raw.glob("*.png")):
        shot = Image.open(p).convert("RGBA")
        d = shot.width
        mask = Image.new("L", (d * 4, d * 4), 0)
        ImageDraw.Draw(mask).ellipse((0, 0, d * 4 - 1, d * 4 - 1), fill=255)
        bg = Image.new("RGBA", (d, d), (0, 0, 0, 255))
        bg.paste(shot, (0, 0), mask.resize((d, d), Image.LANCZOS))
        bg.convert("RGB").save(out / p.name)
        first = first or p
    return raw / "en_3_struggle.png" if (raw / "en_3_struggle.png").exists() else first


if __name__ == "__main__":
    STORE.mkdir(exist_ok=True)
    launcher_icons()
    store_icon()
    hero_screens = {}
    shot = screenshots()
    for lang in TAGLINES:
        cand = STORE / "raw" / f"{lang}_3_struggle.png"
        hero(lang, cand if cand.exists() else shot)
    print("assets generated")
