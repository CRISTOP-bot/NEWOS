#!/usr/bin/env python3
"""Generate the NEWOS brand family.

The official NEWOS mark is a single pixel-art cat mascot. This file emits the
same crisp sprite for the application icon, favicon, boot splash and wallpapers
so the website and system branding stay in sync. App icons retain their own
visual language and are not part of the mascot mark.
"""

import os
import shutil
import subprocess

ROOT = os.path.dirname(os.path.abspath(__file__))
BRAND = os.path.join(ROOT, "..", "brand")
ICONS = os.path.join(BRAND, "app-icons")
WEB = os.path.join(ROOT, "..", "web")

# Windows 95 face colours plus the NEWOS rainbow.
BLACK = "#000000"
DARK = "#404040"
SHADOW = "#808080"
FACE = "#C0C0C0"
LIGHT = "#FFFFFF"
WHITE = "#F4F5FA"
NAVY = "#29305D"
DEEP = "#14162E"
BLUE = "#4A4DC8"
CYAN = "#35B6C8"
GREEN = "#35A853"
LIME = "#7BD45A"
YELLOW = "#FFD23F"
GOLD = "#DC8621"
ORANGE = "#FF7A3C"
RED = "#C42B1C"
SKY = "#5AA9E6"
DARKBLUE = "#102040"
PERI = "#A1A5BB"
TEAL = "#008080"

def write(path, body):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(body)
    print(os.path.relpath(path, ROOT))


def head(w, h, label, crisp=False):
    extra = ' shape-rendering="crispEdges"' if crisp else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}"'
            f' width="{w}" height="{h}" role="img" aria-label="{label}"'
            f'{extra}>\n<title>{label}</title>\n')


def pixel_mascot(mono=False):
    """Pixel-art NEWOS cat sprite on a 48x48 grid; no lettering or old mark."""
    colors = {
        "out": "#171923", "fur": "#F3EBDD", "fur2": "#D9D3C9",
        "slate": "#59627D", "slate2": "#75809B", "hood": "#30364B",
        "hoodhi": "#424A63", "eye": "#FFF5DE", "pink": "#E8A3A4",
    }
    if mono:
        colors = {"out": "#11131B", "fur": "#F4F5FA", "fur2": "#D9DCE5",
                  "slate": "#9AA1B4", "slate2": "#B9BECA", "hood": "#454B5C",
                  "hoodhi": "#777E8F", "eye": "#FFFFFF", "pink": "#D9DCE5"}
    parts = [
        # tail, behind the body
        '<polygon points="32,30 35,30 35,28 39,28 39,30 42,30 42,32 45,32 45,36 42,36 42,39 38,39 38,37 35,37 35,35 32,35" fill="{out}"/>',
        '<polygon points="35,31 38,31 38,30 40,30 40,32 43,32 43,34 44,34 44,35 41,35 41,37 38,37 38,35 35,35" fill="{slate}"/>',
        '<rect x="40" y="34" width="4" height="2" fill="{fur}"/>',
        # hoodie and paws
        '<polygon points="14,27 33,27 36,30 37,35 37,39 34,43 12,43 9,39 10,33 12,29" fill="{out}"/>',
        '<polygon points="15,29 32,29 34,31 35,35 35,38 33,41 14,41 12,38 12,34 13,31" fill="{hood}"/>',
        '<rect x="14" y="31" width="3" height="6" fill="{hoodhi}"/>',
        '<rect x="31" y="31" width="3" height="6" fill="{hoodhi}"/>',
        '<polygon points="12,31 15,31 15,37 13,39 10,38 10,35" fill="{out}"/>',
        '<rect x="11" y="33" width="3" height="5" fill="{hoodhi}"/>',
        '<rect x="10" y="36" width="3" height="3" fill="{fur}"/>',
        '<polygon points="33,31 36,31 38,34 38,38 35,39 33,37" fill="{out}"/>',
        '<rect x="35" y="33" width="3" height="5" fill="{hoodhi}"/>',
        '<rect x="36" y="36" width="3" height="3" fill="{fur}"/>',
        '<rect x="17" y="38" width="6" height="7" fill="{out}"/>',
        '<rect x="18" y="39" width="4" height="5" fill="{fur}"/>',
        '<rect x="18" y="42" width="4" height="2" fill="{fur2}"/>',
        '<rect x="27" y="38" width="6" height="7" fill="{out}"/>',
        '<rect x="28" y="39" width="4" height="5" fill="{fur}"/>',
        '<rect x="28" y="42" width="4" height="2" fill="{fur2}"/>',
        '<rect x="23" y="31" width="2" height="9" fill="#222634"/>',
        '<rect x="21" y="32" width="2" height="3" fill="{fur2}"/>',
        '<rect x="26" y="32" width="2" height="3" fill="{fur2}"/>',
        # head and ears
        '<polygon points="7,16 8,11 10,10 10,7 13,7 13,4 17,4 17,6 20,9 23,10 27,10 30,8 32,5 35,5 35,8 38,8 39,11 41,12 41,17 40,22 38,26 35,29 13,29 10,27 8,23" fill="{out}"/>',
        '<polygon points="10,16 11,12 13,11 13,8 16,8 16,7 17,9 20,11 23,12 27,12 30,10 33,8 34,9 34,11 37,11 38,13 39,16 39,21 37,24 34,27 14,27 11,25 9,21" fill="{slate}"/>',
        '<polygon points="13,10 14,8 16,8 17,10 20,12 18,13 15,12" fill="{fur}"/>',
        '<polygon points="30,12 33,9 34,9 34,12 37,12 38,14 35,13 32,14" fill="{fur}"/>',
        # cheeks, pixel visor and eyes
        '<polygon points="10,20 14,20 16,22 19,23 29,23 32,21 36,20 39,20 38,23 35,25 32,27 16,27 12,25 10,23" fill="{fur}"/>',
        '<rect x="13" y="22" width="4" height="3" fill="{fur2}"/>',
        '<rect x="33" y="22" width="4" height="3" fill="{fur2}"/>',
        '<polygon points="12,15 15,14 20,14 22,15 26,15 28,14 33,14 36,15 36,21 34,23 28,23 26,22 22,22 20,23 14,23 12,21" fill="{out}"/>',
        '<rect x="16" y="16" width="3" height="5" fill="{eye}"/>',
        '<rect x="30" y="16" width="3" height="5" fill="{eye}"/>',
        '<rect x="23" y="23" width="3" height="2" fill="{pink}"/>',
        '<rect x="22" y="24" width="2" height="2" fill="{out}"/>',
        '<rect x="25" y="24" width="2" height="2" fill="{out}"/>',
        # collar
        '<rect x="14" y="27" width="20" height="3" fill="{out}"/>',
        '<rect x="16" y="28" width="16" height="2" fill="{hoodhi}"/>',
    ]
    return "\n".join(part.format(**colors) for part in parts)


def mascot_svg(label="NEWOS pixel-art mascot", background=None, mono=False):
    body = head(48, 48, label, crisp=True)
    if background:
        body += f'<rect width="48" height="48" fill="{background}"/>\n'
    body += '<g>\n' + pixel_mascot(mono=mono) + '\n</g>\n</svg>\n'
    return body


def master():
    body = head(512, 512, "NEWOS pixel-art cat mascot", crisp=True)
    body += '<rect x="8" y="8" width="496" height="496" rx="72" fill="#ECE8DD"/>\n'
    body += '<g transform="translate(0 0) scale(10.6666667)">\n' + pixel_mascot() + '\n</g>\n</svg>\n'
    return body


def mono():
    body = head(512, 512, "NEWOS monochrome pixel-art cat mascot", crisp=True)
    body += '<g transform="translate(0 0) scale(10.6666667)">\n' + pixel_mascot(mono=True) + '\n</g>\n</svg>\n'
    return body


def boot():
    body = head(512, 512, "NEWOS boot pixel-art cat mascot", crisp=True)
    body += '<rect x="8" y="8" width="496" height="496" rx="72" fill="#101522"/>\n'
    body += '<g transform="translate(0 0) scale(10.6666667)">\n' + pixel_mascot() + '\n</g>\n</svg>\n'
    return body


# --- Windows 95 style app icons -------------------------------------------

def R(x, y, w, h, fill, stroke=BLACK):
    s = f' stroke="{stroke}"' if stroke else ""
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{fill}"{s}/>'


def P(points, fill, stroke=BLACK):
    s = f' stroke="{stroke}"' if stroke else ""
    return f'<polygon points="{points}" fill="{fill}"{s}/>'


def L(x1, y1, x2, y2, color, width=1):
    return (f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"'
            f' stroke="{color}" stroke-width="{width}"/>')


def icon_tile(glyph):
    """A 32x32 Win95 beveled tile with a transparent outside."""
    plate = (
        R(1, 1, 30, 30, FACE) +
        '<path d="M2 30V2h28" fill="none" stroke="%s" stroke-width="1"/>' % LIGHT +
        '<path d="M3 30h27V3" fill="none" stroke="%s" stroke-width="1"/>' % SHADOW +
        '<path d="M4 29h25V4" fill="none" stroke="%s" stroke-width="1"/>' % DARK
    )
    return head(32, 32, "NEWOS app icon", crisp=True) + plate + glyph + "\n</svg>\n"


def icon_shell():
    g = (R(4, 5, 24, 17, FACE) + R(6, 7, 20, 11, DARKBLUE) +
         L(8, 9, 12, 12, LIME, 2) + L(12, 12, 8, 15, LIME, 2) +
         R(15, 14, 7, 2, YELLOW) +
         R(13, 22, 6, 3, FACE) + R(9, 26, 14, 2, FACE))
    return icon_tile(g)


def icon_desktop():
    g = (R(4, 4, 24, 24, FACE) + R(5, 5, 22, 6, BLUE) +
         R(6, 6, 5, 3, ORANGE) + R(12, 6, 5, 3, LIME) +
         R(6, 10, 5, 2, CYAN) + R(12, 10, 5, 2, BLUE) +
         R(5, 12, 22, 15, DARKBLUE) +
         R(8, 15, 10, 2, FACE) + R(8, 19, 16, 2, SHADOW) +
         R(8, 23, 12, 2, SHADOW))
    return icon_tile(g)


def icon_about():
    g = (R(4, 4, 24, 19, FACE) + R(6, 6, 20, 14, DARKBLUE) +
         R(13, 8, 6, 2, WHITE) + R(17, 10, 2, 2, WHITE) +
         R(14, 12, 4, 2, WHITE) + R(14, 14, 2, 3, WHITE) +
         R(14, 18, 2, 2, WHITE) +
         R(13, 23, 6, 3, FACE) + R(9, 26, 14, 2, FACE))
    return icon_tile(g)


def icon_free():
    g = (R(6, 8, 20, 16, FACE) + R(9, 11, 14, 10, BLUE) +
         R(12, 14, 8, 4, CYAN))
    for x in (8, 13, 18, 23):
        g += R(x, 5, 2, 3, SHADOW) + R(x, 24, 2, 3, SHADOW)
    return icon_tile(g)


def icon_ps():
    g = (R(4, 4, 20, 22, FACE) + R(5, 5, 18, 5, BLUE) +
         R(7, 12, 10, 2, SHADOW) + R(7, 16, 14, 2, SHADOW) +
         R(7, 20, 8, 2, SHADOW) +
         R(10, 8, 20, 22, FACE) + R(11, 9, 18, 5, CYAN) +
         R(13, 16, 10, 2, SHADOW) + R(13, 20, 14, 2, SHADOW) +
         R(13, 24, 8, 2, SHADOW))
    return icon_tile(g)


def icon_img():
    g = (R(4, 4, 24, 24, FACE) + R(6, 6, 20, 20, SKY) +
         P("6,26 13,14 18,20 22,12 26,18 26,26", GREEN) +
         R(20, 8, 4, 4, YELLOW))
    return icon_tile(g)


def icon_vid():
    g = R(3, 8, 26, 16, DARK)
    for y in (9, 13, 17, 21):
        g += R(4, y, 3, 2, FACE) + R(25, y, 3, 2, FACE)
    g += P("12,11 22,16 12,21", WHITE)
    return icon_tile(g)


def icon_newpkg():
    g = (P("4,12 16,6 28,12 16,18", GOLD) +
         P("4,12 16,18 16,28 4,22", FACE) +
         P("28,12 16,18 16,28 28,22", SHADOW) +
         R(14, 17, 4, 11, YELLOW))
    return icon_tile(g)


def icon_newfetch():
    g = (R(4, 4, 24, 19, FACE) + R(6, 6, 20, 14, DARKBLUE) +
         R(8, 8, 5, 5, ORANGE) + R(14, 8, 5, 5, LIME) +
         R(8, 14, 5, 4, CYAN) + R(14, 14, 5, 4, BLUE) +
         R(13, 23, 6, 3, FACE) + R(9, 26, 14, 2, FACE))
    return icon_tile(g)


def icon_voxel():
    g = (R(4, 4, 24, 20, TEAL) +
         R(5, 5, 22, 4, FACE) + R(6, 6, 12, 2, BLUE) +
         R(6, 11, 20, 11, FACE) + R(7, 12, 18, 3, BLUE) +
         R(8, 17, 10, 2, SHADOW) + R(8, 20, 14, 2, SHADOW) +
         R(4, 25, 24, 3, FACE))
    return icon_tile(g)


def icon_tinygl():
    g = (R(4, 4, 24, 24, DARKBLUE) +
         '<polygon points="16,7 26,24 6,24" fill="none" stroke="%s" stroke-width="2"/>' % WHITE +
         L(16, 7, 16, 18, CYAN, 2) + L(16, 18, 9, 24, CYAN, 2) +
         L(16, 18, 23, 24, CYAN, 2) + R(14, 16, 4, 4, YELLOW))
    return icon_tile(g)


ICON_BUILDERS = {
    "shell": icon_shell,
    "desktop": icon_desktop,
    "about": icon_about,
    "free": icon_free,
    "ps": icon_ps,
    "img": icon_img,
    "vid": icon_vid,
    "newpkg": icon_newpkg,
    "newfetch": icon_newfetch,
    "voxel": icon_voxel,
    "tinygl": icon_tinygl,
}


def mascot_group(tx, ty, scale, mono=False):
    return (f'<g transform="translate({tx} {ty}) scale({scale})">\n'
            + pixel_mascot(mono=mono) + '\n</g>\n')


def favicon():
    body = head(64, 64, "NEWOS pixel-art cat mascot", crisp=True)
    body += '<rect x="2" y="2" width="60" height="60" rx="10" fill="#ECE8DD"/>\n'
    body += mascot_group(2, 2, 1.25)
    return body + '</svg>\n'


# --- Limine wallpaper and splash ------------------------------------------

def wallpaper():
    body = head(1920, 1080, "NEWOS boot wallpaper", crisp=True) + (
        '  <rect width="1920" height="1080" fill="#101522"/>\n'
        '  <path d="M0 0h1920v18H0z" fill="#343D58"/>\n'
        '  <path d="M0 1062h1920v18H0z" fill="#343D58"/>\n'
        '  <g opacity=".22"><path d="M0 0h380L0 540z" fill="#59627D"/>'
        '<path d="M1920 1080h-420l420-500z" fill="#424A63"/></g>\n')
    body += mascot_group(180, 130, 16)
    body += ('<text x="930" y="460" font-family="DejaVu Sans Mono, monospace" '
             'font-weight="bold" font-size="156" letter-spacing="12" fill="#F3EBDD">NEWOS</text>\n'
             '<text x="938" y="540" font-family="DejaVu Sans Mono, monospace" '
             'font-size="30" letter-spacing="4" fill="#A1A5BB">A SMALL SYSTEM WITH ROOM TO GROW</text>\n'
             '<rect x="938" y="584" width="620" height="6" fill="#75809B"/>\n'
             '<text x="938" y="650" font-family="DejaVu Sans Mono, monospace" '
             'font-size="24" letter-spacing="3" fill="#A1A5BB">0.3.0-gui / x86_64 / LIMINE</text>\n'
             '</svg>\n')
    return body


def desktop_wallpaper():
    """In-OS wallpaper with the NEWOS pixel mascot, without boot-menu copy."""
    body = head(1920, 1080, "NEWOS desktop wallpaper", crisp=True) + (
        '  <rect width="1920" height="1080" fill="#101522"/>\n'
        '  <path d="M0 0h1920v16H0z" fill="#343D58" opacity=".75"/>\n'
        '  <g opacity=".18"><path d="M0 1080V760L360 1080z" fill="#59627D"/>'
        '<path d="M1920 0v320L1560 0z" fill="#424A63"/></g>\n')
    body += mascot_group(1430, 112, 9)
    return body + '</svg>\n'


def splash():
    body = head(640, 400, "NEWOS pixel-art splash", crisp=True) + (
        '  <rect width="640" height="400" fill="#101522"/>\n'
        '  <path d="M0 0h640v8H0z" fill="#343D58"/>\n')
    body += mascot_group(28, 12, 7.6)
    body += ('<text x="390" y="174" font-family="DejaVu Sans Mono, monospace" '
             'font-weight="bold" font-size="43" letter-spacing="3" fill="#F3EBDD">NEWOS</text>\n'
             '<text x="392" y="208" font-family="DejaVu Sans Mono, monospace" '
             'font-size="12" letter-spacing="1" fill="#A1A5BB">A SMALL SYSTEM WITH ROOM TO GROW</text>\n'
             '<rect x="392" y="232" width="210" height="4" fill="#75809B"/>\n'
             '<text x="392" y="266" font-family="DejaVu Sans Mono, monospace" '
             'font-size="12" fill="#A1A5BB">0.3.0-gui / x86_64</text>\n'
             '</svg>\n')
    return body


def render(svg_path, png_path, width=None):
    tool = shutil.which("rsvg-convert")
    if not tool:
        print("rsvg-convert not found; keeping existing", os.path.relpath(png_path, ROOT))
        return
    cmd = [tool, "-o", png_path]
    if width:
        cmd += ["-w", str(width)]
    cmd.append(svg_path)
    subprocess.run(cmd, check=True)
    print(os.path.relpath(png_path, ROOT))


def main():
    os.makedirs(BRAND, exist_ok=True)
    os.makedirs(ICONS, exist_ok=True)
    os.makedirs(os.path.join(WEB, "assets"), exist_ok=True)

    write(os.path.join(BRAND, "newos.svg"), master())
    write(os.path.join(BRAND, "newos-mono.svg"), mono())
    write(os.path.join(BRAND, "newos-boot.svg"), boot())
    write(os.path.join(BRAND, "newos-mascot.svg"), mascot_svg())
    write(os.path.join(WEB, "assets", "newos-mascot.svg"), mascot_svg())
    write(os.path.join(WEB, "favicon.svg"), favicon())
    write(os.path.join(BRAND, "newos-limine.svg"), wallpaper())
    write(os.path.join(BRAND, "newos-wallpaper.svg"), desktop_wallpaper())
    write(os.path.join(BRAND, "newos-splash.svg"), splash())
    for name, builder in ICON_BUILDERS.items():
        write(os.path.join(ICONS, name + ".svg"), builder())

    render(os.path.join(BRAND, "newos.svg"),
           os.path.join(BRAND, "newos-1024.png"), 1024)
    render(os.path.join(BRAND, "newos-mascot.svg"),
           os.path.join(BRAND, "newos-mascot.png"), 1024)
    render(os.path.join(BRAND, "newos-mascot.svg"),
           os.path.join(WEB, "assets", "newos-mascot.png"), 1024)
    render(os.path.join(WEB, "favicon.svg"),
           os.path.join(WEB, "favicon.png"), 64)
    render(os.path.join(BRAND, "newos-limine.svg"),
           os.path.join(BRAND, "newos-limine.png"), 1920)
    render(os.path.join(BRAND, "newos-splash.svg"),
           os.path.join(BRAND, "newos-splash.png"), 640)
    bmp_tool = shutil.which("magick") or shutil.which("convert")
    if bmp_tool:
        subprocess.run([bmp_tool,
                        os.path.join(BRAND, "newos-splash.png"),
                        "-type", "TrueColor",
                        "BMP3:" + os.path.join(BRAND, "newos-splash.bmp")],
                       check=True)
        print("brand/newos-splash.bmp")
        # The in-OS wallpaper is a BMP because that is what the NEWOS img
        # codec decodes (24/32-bit uncompressed). It is rendered small on
        # purpose: the desktop scales it to the panel at boot, so a 640x360
        # plate keeps the initramfs cost under a megabyte.
        small = os.path.join(BRAND, "newos-wallpaper-small.png")
        render(os.path.join(BRAND, "newos-wallpaper.svg"), small, 640)
        subprocess.run([bmp_tool, small,
                        "-type", "TrueColor",
                        "BMP3:" + os.path.join(BRAND, "newos-wallpaper.bmp")],
                       check=True)
        os.remove(small)
        print("brand/newos-wallpaper.bmp")


if __name__ == "__main__":
    main()
