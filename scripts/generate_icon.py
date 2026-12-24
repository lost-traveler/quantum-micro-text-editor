#!/usr/bin/env python3
"""
Generador de ícono pixel art (64×64, estética 16 bits) para quantum.app.
Basado en las proporciones, silueta, contraste de barril oscuro / tapa metálica
y clip de flecha con plumas del Parker Jotter de la foto de referencia (96040h.png).

Paleta estricta: fondo negro sólido (#000000) y únicamente matices/luces de #ad795a.
Sin dependencias externas: codifica PNGs RGBA con struct + zlib, escala con
nearest-neighbor puro (bordes nítidos) y empaqueta directamente AppIcon.icns.
"""

import math
import os
import struct
import zlib

SIZE = 64

# Color base exacto: #ad795a -> RGB (173, 121, 90)
BASE_R, BASE_G, BASE_B = 0xAD, 0x79, 0x5A


def shade(factor: float) -> tuple[int, int, int, int]:
    """Genera un matiz monocromático derivado estrictamente de #ad795a."""
    if factor <= 1.0:
        r = round(BASE_R * factor)
        g = round(BASE_G * factor)
        b = round(BASE_B * factor)
    else:
        t = min(1.0, factor - 1.0)
        r = round(BASE_R + (255 - BASE_R) * t)
        g = round(BASE_G + (255 - BASE_G) * t)
        b = round(BASE_B + (255 - BASE_B) * t)
    return (max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)), 0xFF)


# Paleta de 16 bits estrictamente derivada de #ad795a sobre #000000
BG = (0x00, 0x00, 0x00, 0xFF)
C0 = shade(0.18)                        # Contorno / negro cálido del barril
C1 = shade(0.32)                        # Barril oscuro sombra
C2 = shade(0.50)                        # Barril oscuro tono medio
C3 = shade(0.74)                        # Cobre medio-oscuro / líneas del clip
C4 = (BASE_R, BASE_G, BASE_B, 0xFF)     # #ad795a exacto
C5 = shade(1.24)                        # Tapa metálica clara
C6 = shade(1.52)                        # Brillo metálico especular
C7 = shade(1.80)                        # Destello puntual máximo

SHADES = [C0, C1, C2, C3, C4, C5, C6, C7]

BAYER = (
    (0.0, 0.5),
    (0.75, 0.25),
)


def quantize(value: float, x: int, y: int, low: int = 0, high: int = 7) -> tuple[int, int, int, int]:
    """Cuantiza intensidad [0, 1] dentro de [low, high] con dithering Bayer 2×2 muy sutil."""
    v = max(0.0, min(1.0, value))
    span = high - low
    scaled = low + v * span
    idx = int(scaled)
    frac = scaled - idx
    if idx < high and frac > 0.38 + BAYER[y & 1][x & 1] * 0.40:
        idx += 1
    return SHADES[max(low, min(high, idx))]


def generate_grid() -> list[list[tuple[int, int, int, int]]]:
    """
    Construye el sprite 64×64 fiel a la foto 96040h.png:
      - Eje esbelto en diagonal de (4.5, 59.5) a (59.5, 4.5)
      - Punta fina y pequeño collar metálico en la punta
      - Barril inferior oscuro brillante con un reflejo longitudinal nítido
      - Tapa superior metálica brillante (alto contraste con el barril)
      - Clip Parker de flecha montado sobre el frente de la tapa con plumas en V
      - Botón pulsador superior estrecho y redondeado
    """
    tip_x, tip_y = 11.5, 52.5
    top_x, top_y = 52.5, 11.5
    dx = top_x - tip_x
    dy = top_y - tip_y
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    nx, ny = -uy, ux  # Normal perpendicular (+ hacia arriba-izquierda)

    filled = [[False] * SIZE for _ in range(SIZE)]
    grid = [[BG] * SIZE for _ in range(SIZE)]

    for y in range(SIZE):
        for x in range(SIZE):
            px = x + 0.5 - tip_x
            py = y + 0.5 - tip_y
            u = (px * ux + py * uy) / length
            perp = px * nx + py * ny

            # Perfil exacto y esbelto del Parker Jotter (96040h.png)
            half_w = 0.0
            part = ""
            if 0.0 <= u < 0.036:
                # Punta fina (ballpoint nib)
                t = u / 0.036
                half_w = 0.45 + t * 0.50
                part = "nib"
            elif 0.036 <= u < 0.075:
                # Pequeño collar/cono metálico brillante de la punta
                t = (u - 0.036) / 0.039
                half_w = 1.05 + t * 0.70
                part = "tip_collar"
            elif 0.075 <= u < 0.575:
                # Barril inferior negro/oscuro ahusado con silueta muy limpia
                t = (u - 0.075) / 0.500
                half_w = 1.75 + (t ** 0.78) * 2.35
                part = "barrel"
            elif 0.575 <= u < 0.875:
                # Tapa superior cilíndrica metálica
                t = (u - 0.575) / 0.300
                half_w = 4.12 + math.sin(t * math.pi * 0.65) * 0.28
                part = "cap"
            elif 0.875 <= u < 0.902:
                # Cuello/escalón oscuro bajo el pulsador
                half_w = 2.75
                part = "neck"
            elif 0.902 <= u <= 0.985:
                # Botón pulsador metálico superior
                t = (u - 0.902) / 0.083
                if t > 0.78:
                    ct = (t - 0.78) / 0.22
                    half_w = 2.55 * math.sqrt(max(0.0, 1.0 - ct * ct * 0.65))
                else:
                    half_w = 2.55
                part = "button"
            else:
                continue

            if abs(perp) > half_w:
                continue

            filled[y][x] = True
            cyl = perp / max(0.4, half_w)  # [-1, +1]

            if part == "nib":
                # Punta fina con micro-brillo
                light = 0.88 if cyl > 0.0 else 0.30
                grid[y][x] = quantize(light, x, y, low=1, high=7)

            elif part == "tip_collar":
                # Anillo cónico metálico brillante
                spec = math.exp(-((cyl - 0.35) ** 2) / 0.14) * 0.58
                light = 0.48 + cyl * 0.30 + spec
                grid[y][x] = quantize(light, x, y, low=3, high=7)

            elif part == "barrel":
                # Barril oscuro brillante (como el negro lacado de 96040h.png)
                # con una banda de reflejo longitudinal muy fina y nítida.
                spec_primary = math.exp(-((cyl - 0.40) ** 2) / 0.055) * 0.92
                spec_secondary = math.exp(-((cyl + 0.58) ** 2) / 0.08) * 0.34
                base_tone = 0.12 + max(0.0, cyl) * 0.16
                # Sutil oscurecimiento junto a la unión con la tapa
                if u > 0.558:
                    base_tone *= 0.45
                light = base_tone + spec_primary + spec_secondary
                grid[y][x] = quantize(light, x, y, low=0, high=5)

            elif part == "cap":
                # Tapa metálica brillante (contraste fuerte con el barril oscuro)
                spec_main = math.exp(-((cyl - 0.46) ** 2) / 0.12) * 0.55
                spec_side = math.exp(-((cyl + 0.35) ** 2) / 0.16) * 0.18
                light = 0.48 + cyl * 0.28 + spec_main + spec_side

                # Unión oscura nítida entre barril y tapa
                if u < 0.586:
                    light = 0.18
                # Borde superior de la tapa
                elif u > 0.864:
                    light *= 0.58

                # --- CLIP EN FORMA DE FLECHA (centrado en el frente superior de la tapa) ---
                # Sutil desplazamiento hacia la cara iluminada-central tal como en la foto.
                clip_c = -0.35
                cp = perp - clip_c
                # Punta de flecha triangular (u: 0.610 .. 0.675)
                if 0.610 <= u < 0.675:
                    t_a = (u - 0.610) / 0.065
                    arrow_hw = 0.30 + t_a * 1.45
                    if abs(cp) <= arrow_hw:
                        if abs(abs(cp) - arrow_hw) < 0.55 or u > 0.666:
                            light = 0.16  # Borde grabado del clip
                        else:
                            light = 0.92 if cp > 0 else 0.72
                # Eje central fino de la flecha (u: 0.675 .. 0.790)
                elif 0.675 <= u < 0.790:
                    if abs(cp) <= 1.05:
                        if abs(abs(cp) - 1.05) < 0.45:
                            light = 0.18
                        else:
                            light = 0.96 if cp > -0.15 else 0.60
                # Plumas / chevrones de la flecha Parker (u: 0.790 .. 0.870)
                elif 0.790 <= u <= 0.870:
                    if abs(cp) <= 1.75:
                        # Tres marcas diagonales en V que evocan las plumas de Parker
                        chevron = (u - 0.790) * 95.0 - abs(cp) * 1.35
                        stripe = math.fmod(max(0.0, chevron), 2.4)
                        if abs(cp) < 0.40:
                            light = 0.22
                        elif stripe < 0.85:
                            light = 0.18
                        else:
                            light = 0.90 if cp > 0 else 0.68

                grid[y][x] = quantize(light, x, y, low=1, high=7)

            elif part == "neck":
                # Ranura oscura entre tapa y pulsador
                light = 0.16 + cyl * 0.12
                grid[y][x] = quantize(light, x, y, low=0, high=3)

            elif part == "button":
                # Pulsador superior de acero brillante
                spec = math.exp(-((cyl - 0.35) ** 2) / 0.14) * 0.58
                light = 0.50 + cyl * 0.28 + spec
                if u > 0.962:
                    light = min(1.0, light + 0.18)
                grid[y][x] = quantize(light, x, y, low=3, high=7)

    # Contorno exterior sutil de 1 px (solo en bordes para nitidez sobre #000000)
    out = [row[:] for row in grid]
    for y in range(SIZE):
        for x in range(SIZE):
            if filled[y][x]:
                continue
            for oy, ox in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                ny_i, nx_i = y + oy, x + ox
                if 0 <= nx_i < SIZE and 0 <= ny_i < SIZE and filled[ny_i][nx_i]:
                    out[y][x] = C0
                    break

    return out


GRID = generate_grid()


def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def encode_png(width: int, height: int, rgba_pixels: bytes) -> bytes:
    """Codifica un PNG RGBA de 8 bits sin librerías externas."""
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw.extend(rgba_pixels[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    return (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", ihdr)
        + png_chunk(b"sRGB", b"\x00")
        + png_chunk(b"pHYs", struct.pack(">IIB", 2835, 2835, 1))
        + png_chunk(b"IDAT", idat)
        + png_chunk(b"IEND", b"")
    )


def render_nearest(target_size: int) -> bytes:
    """Escala la cuadrícula 64×64 usando nearest-neighbor puro (bordes nítidos)."""
    out = bytearray(target_size * target_size * 4)
    idx = 0
    for y in range(target_size):
        sy = (y * SIZE) // target_size
        row = GRID[sy]
        for x in range(target_size):
            sx = (x * SIZE) // target_size
            r, g, b, a = row[sx]
            out[idx] = r
            out[idx + 1] = g
            out[idx + 2] = b
            out[idx + 3] = a
            idx += 4
    return bytes(out)


def build_icns(entries: list[tuple[bytes, int]]) -> bytes:
    """Construye un archivo binario Apple ICNS estándar con entradas PNG."""
    png_cache: dict[int, bytes] = {}
    body = bytearray()
    for ostype, px in entries:
        if px not in png_cache:
            png_cache[px] = encode_png(px, px, render_nearest(px))
        png_data = png_cache[px]
        body.extend(ostype)
        body.extend(struct.pack(">I", 8 + len(png_data)))
        body.extend(png_data)
    return b"icns" + struct.pack(">I", 8 + len(body)) + bytes(body)


def main() -> None:
    script_dir = os.path.dirname(os.path.abspath(__file__))
    project_dir = os.path.dirname(script_dir)
    resources_dir = os.path.join(project_dir, "Resources")
    os.makedirs(resources_dir, exist_ok=True)

    icns_entries = [
        (b"icp4", 16),
        (b"ic11", 32),
        (b"icp5", 32),
        (b"ic12", 64),
        (b"icp6", 64),
        (b"ic07", 128),
        (b"ic13", 256),
        (b"ic08", 256),
        (b"ic14", 512),
        (b"ic09", 512),
        (b"ic10", 1024),
    ]

    icns_path = os.path.join(resources_dir, "AppIcon.icns")
    with open(icns_path, "wb") as f:
        f.write(build_icns(icns_entries))

    preview_path = os.path.join(resources_dir, "AppIcon_preview.png")
    with open(preview_path, "wb") as f:
        f.write(encode_png(512, 512, render_nearest(512)))

    print(f"Ícono basado en 96040h.png generado en: {icns_path}")
    print(f"Vista previa en:                        {preview_path}")


if __name__ == "__main__":
    main()
