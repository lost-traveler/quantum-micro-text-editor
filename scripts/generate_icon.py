#!/usr/bin/env python3
"""
Generador de ícono pixel art (64×64, estética 16 bits) para quantum.app.
Representa exclusivamente el bolígrafo Parker Jotter en diagonal sobre fondo negro
sólido (#000000), utilizando únicamente matices y luces derivados de #ad795a.

Sin dependencias externas: escribe PNGs RGBA directamente con struct + zlib,
escala con nearest-neighbor puro (bordes nítidos) y empaqueta directamente
el archivo binario Apple ICNS (Contents/Resources/AppIcon.icns) con todas las
resoluciones estándar (16 a 1024 px).
"""

import math
import os
import struct
import zlib

SIZE = 64

# Base exacta: #ad795a -> RGB (173, 121, 90)
BASE_R, BASE_G, BASE_B = 0xAD, 0x79, 0x5A


def shade(factor: float) -> tuple[int, int, int, int]:
    """Genera un matiz monocromático de #ad795a."""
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


# Paleta monocromática de 16 bits derivada estrictamente de #ad795a sobre #000000
BG = (0x00, 0x00, 0x00, 0xFF)   # Fondo negro sólido (#000000)
C_OUTLINE = shade(0.24)         # Sombra más profunda / contorno pixel art
C_DARK    = shade(0.46)         # Bronce oscuro
C_MIDDARK = shade(0.72)         # Cobre medio-oscuro
C_BASE    = (BASE_R, BASE_G, BASE_B, 0xFF)  # #ad795a exacto
C_LIGHT   = shade(1.24)         # Luz cálida de #ad795a
C_SPEC    = shade(1.52)         # Brillo metálico de #ad795a
C_GLEAM   = shade(1.78)         # Destello puntual máximo

SHADES = [C_DARK, C_MIDDARK, C_BASE, C_LIGHT, C_SPEC, C_GLEAM]

# Dithering ordenado Bayer 2×2 muy sutil para textura metálica de 16 bits
BAYER = (
    (0.0, 0.5),
    (0.75, 0.25),
)


def pick_shade(value: float, x: int, y: int) -> tuple[int, int, int, int]:
    """Cuantiza intensidad [0, 1] a la rampa de #ad795a con dithering sutil de 16 bits."""
    v = max(0.0, min(1.0, value))
    scaled = v * (len(SHADES) - 1)
    idx = int(scaled)
    frac = scaled - idx
    if idx < len(SHADES) - 1 and frac > 0.35 + BAYER[y & 1][x & 1] * 0.45:
        idx += 1
    return SHADES[idx]


def generate_grid() -> list[list[tuple[int, int, int, int]]]:
    """Construye la cuadrícula pixel art 64×64 del bolígrafo Parker Jotter."""
    # Eje diagonal del bolígrafo: punta (tip) abajo-izquierda -> botón (top) arriba-derecha
    tip_x, tip_y = 9.0, 55.0
    top_x, top_y = 54.5, 9.5
    dx = top_x - tip_x
    dy = top_y - tip_y
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length      # Vector unitario hacia el botón superior
    nx, ny = -uy, ux                       # Normal perpendicular (apunta hacia arriba-izquierda)

    # Máscara booleana del cuerpo y clip para aplicar contorno pixel art de 1 px al final
    filled = [[False] * SIZE for _ in range(SIZE)]
    color_grid = [[BG] * SIZE for _ in range(SIZE)]

    for y in range(SIZE):
        for x in range(SIZE):
            px = x + 0.5 - tip_x
            py = y + 0.5 - tip_y
            along = px * ux + py * uy      # Coordenada a lo largo del bolígrafo [0..length]
            perp = px * nx + py * ny       # Distancia perpendicular (+ arriba-izq, - abajo-der)
            u = along / length

            # --- 1) CUERPO DEL PARKER JOTTER ---
            in_body = False
            half_w = 0.0
            part = ""

            if 0.0 <= u < 0.045:
                # Punta fina del bolígrafo (nib)
                t = u / 0.045
                half_w = 0.65 + t * 0.55
                part = "nib"
                in_body = abs(perp) <= half_w
            elif 0.045 <= u < 0.225:
                # Cono metálico cónico clásico de la Parker Jotter
                t = (u - 0.045) / 0.180
                half_w = 1.25 + (t ** 0.92) * 3.15
                part = "cone"
                in_body = abs(perp) <= half_w
            elif 0.225 <= u < 0.565:
                # Cuerpo inferior ahusado (tapered barrel)
                t = (u - 0.225) / 0.340
                half_w = 4.40 + (t ** 0.85) * 1.15
                part = "lower"
                in_body = abs(perp) <= half_w
            elif 0.565 <= u < 0.595:
                # Anillo central distintivo
                half_w = 5.65
                part = "band"
                in_body = abs(perp) <= half_w
            elif 0.595 <= u < 0.865:
                # Tapa / cuerpo superior cilíndrico
                t = (u - 0.595) / 0.270
                half_w = 5.50 - (t * 0.35)
                part = "upper"
                in_body = abs(perp) <= half_w
            elif 0.865 <= u < 0.890:
                # Cuello escalonado antes del botón pulsador
                half_w = 3.85
                part = "collar"
                in_body = abs(perp) <= half_w
            elif 0.890 <= u <= 0.985:
                # Botón superior pulsador característico del Parker Jotter
                t = (u - 0.890) / 0.095
                if t > 0.78:
                    # Corona ligeramente redondeada
                    cap_t = (t - 0.78) / 0.22
                    half_w = 3.55 * math.sqrt(max(0.0, 1.0 - cap_t * cap_t * 0.75))
                else:
                    half_w = 3.55
                part = "button"
                in_body = abs(perp) <= half_w

            # --- 2) CLIP ICÓNICO EN FORMA DE FLECHA (lado inferior-derecho, perp < 0) ---
            in_clip = False
            clip_light = 0.0
            if 0.565 <= u <= 0.868:
                # Separación del clip respecto al cuerpo (deja una ranura de sombra)
                if 0.840 <= u <= 0.868:
                    # Anclaje superior del clip en el cuerpo
                    if -8.6 <= perp <= -4.4:
                        in_clip = True
                        clip_light = 0.78 if perp > -6.5 else 0.32
                elif 0.655 <= u < 0.840:
                    # Brazo estrecho del clip con leve curvatura hacia afuera
                    t = (u - 0.655) / 0.185
                    center = -7.8 - (1.0 - t) * 0.55
                    if abs(perp - center) <= 1.25:
                        in_clip = True
                        # Relieve metálico del brazo + pequeña muesca de "pluma" cerca de la punta
                        local = (perp - center) / 1.25
                        clip_light = 0.86 if local > 0.1 else (0.58 if local > -0.45 else 0.28)
                        if 0.70 <= u <= 0.73 and local < -0.2:
                            clip_light *= 0.62
                elif 0.565 <= u < 0.655:
                    # Punta triangular en forma de flecha del clip Parker
                    t = (u - 0.565) / 0.090  # 0 en la punta de flecha, 1 en la base ancha
                    center = -8.35
                    arrow_half = 0.55 + t * 2.55
                    if abs(perp - center) <= arrow_half:
                        in_clip = True
                        local = (perp - center) / max(0.5, arrow_half)
                        # Faceta iluminada superior + faceta sombreada inferior
                        clip_light = 0.92 if local > 0.05 else 0.42

            if in_body:
                filled[y][x] = True
                # Coordenada cilíndrica normalizada [-1, 1] (+ arriba-izq iluminado, - abajo-der en sombra)
                cyl = perp / max(0.5, half_w)
                # Iluminación cilíndrica estilo pixel art de 16 bits con banda especular
                diffuse = 0.50 + cyl * 0.42
                spec_band = math.exp(-((cyl - 0.38) ** 2) / 0.095) * 0.52
                rim_light = math.exp(-((cyl + 0.78) ** 2) / 0.04) * 0.14
                light = diffuse + spec_band + rim_light

                if part == "nib":
                    light = 0.95 if cyl > 0 else 0.38
                elif part == "cone":
                    # Cono brillante pulido
                    light = 0.42 + cyl * 0.42 + math.exp(-((cyl - 0.36) ** 2) / 0.08) * 0.62
                elif part == "lower":
                    # Cuerpo ligeramente más satinado/oscuro para contraste con tapa metálica
                    light = (0.36 + cyl * 0.36 + math.exp(-((cyl - 0.34) ** 2) / 0.11) * 0.34)
                    # Línea fina de transición entre cono y cuerpo
                    if u < 0.242:
                        light *= 0.62
                elif part == "band":
                    # Anillo central brillante con bisel
                    if u < 0.576:
                        light = 0.22
                    else:
                        light = 0.72 + cyl * 0.25 + math.exp(-((cyl - 0.32) ** 2) / 0.12) * 0.30
                elif part == "upper":
                    # Tapa superior metálica más clara y pulida
                    light = 0.46 + cyl * 0.38 + math.exp(-((cyl - 0.40) ** 2) / 0.085) * 0.58
                    if u > 0.850:
                        light *= 0.68
                elif part == "collar":
                    light = 0.25 + cyl * 0.18
                elif part == "button":
                    light = 0.48 + cyl * 0.36 + math.exp(-((cyl - 0.35) ** 2) / 0.10) * 0.48
                    if u > 0.955 and cyl > -0.1:
                        light = min(1.0, light + 0.25)

                color_grid[y][x] = pick_shade(light, x, y)

            elif in_clip:
                filled[y][x] = True
                color_grid[y][x] = pick_shade(clip_light, x, y)

    # Contorno exterior nítido de 1 px (solo en los bordes vecinos, estilo sprite 16 bits)
    result = [row[:] for row in color_grid]
    for y in range(SIZE):
        for x in range(SIZE):
            if filled[y][x]:
                continue
            has_neighbor = False
            for oy, ox in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                ny_i, nx_i = y + oy, x + ox
                if 0 <= nx_i < SIZE and 0 <= ny_i < SIZE and filled[ny_i][nx_i]:
                    has_neighbor = True
                    break
            if has_neighbor:
                result[y][x] = C_OUTLINE

    return result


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

    print(f"Ícono 16-bit generado en: {icns_path}")
    print(f"Vista previa en:          {preview_path}")


if __name__ == "__main__":
    main()
