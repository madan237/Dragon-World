#!/usr/bin/env python3
"""Dragon Kingdom - original UI icon set.

Every glyph below is hand-authored SVG geometry (no downloaded icon packs).
Shared visual system: rounded 232px back plate with warm 2px rim, tinted
vertical gradient, soft sheen, one warm-dark keyline, two-tone glyph with a
6px darker offset plate and a single highlight wedge.

Run:  python3 assets/icons/_build/make_icons.py
Rasterised with ImageMagick 7 (`magick -background none`).
"""
import json
import math
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SVG_DIR = os.path.join(ROOT, "svg")
PNG256 = os.path.join(ROOT, "png", "256")
PNG64 = os.path.join(ROOT, "png", "64")

INK = "#11162B"
PARCH = "#F8F2E4"
GOLD = "#F5C451"
CORAL = "#FF7A59"
IVORY = "#FFF3C9"
JADE = "#43D6A0"
CYAN = "#54C8FF"
VIOLET = "#A879FF"

# name: (accent base, dark, highlight, secondary accent, gem, plate tint)
# plate is derived from the accent so every tile feels part of one family.
ICONS = {}

def icon(name, base, dark, hi=IVORY, accent=GOLD, gem=CORAL, tint=None):
    ICONS[name] = dict(b=base, d=dark, h=hi, a=accent, g=gem, tint=tint or base)


# ---------------------------------------------------------------- glyphs ----
GLYPHS = {}

GLYPHS["coin"] = """
<circle cx="128" cy="128" r="62" fill="{b}"/>
<circle cx="128" cy="128" r="46" fill="none" stroke="{d}" stroke-width="8"/>
<path d="M128 96 L154 128 L128 160 L102 128 Z" fill="{d}"/>
<path d="M128 108 L144 128 L128 148 L112 128 Z" fill="{a}" opacity="0.6"/>
<path d="M88 108 C96 92 112 80 130 78" fill="none" stroke="{h}" stroke-width="8" opacity="0.65"/>
"""

GLYPHS["essence"] = """
<path d="M128 54 C158 100 178 122 178 148 C178 176 156 198 128 198 C100 198 78 176 78 148 C78 122 98 100 128 54 Z" fill="{b}"/>
<path d="M128 108 C144 134 154 146 154 160 C154 176 142 186 128 186 C114 186 102 176 102 160 C102 146 112 134 128 108 Z" fill="{d}" opacity="0.55"/>
<path d="M108 150 C108 136 116 124 124 110" fill="none" stroke="{h}" stroke-width="7" opacity="0.7"/>
<path d="M190 78 L193 86 L201 89 L193 92 L190 100 L187 92 L179 89 L187 86 Z" fill="{h}" opacity="0.85"/>
<path d="M64 104 L66 110 L72 112 L66 114 L64 120 L62 114 L56 112 L62 110 Z" fill="{h}" opacity="0.6"/>
"""

GLYPHS["shard"] = """
<path d="M128 50 L176 110 L158 198 L98 198 L80 110 Z" fill="{b}"/>
<path d="M128 50 L176 110 L158 198 L128 198 Z" fill="{d}" opacity="0.5"/>
<path d="M128 74 L100 118" fill="none" stroke="{h}" stroke-width="7" opacity="0.6"/>
<path d="M143 120 L136 176" fill="none" stroke="{h}" stroke-width="4" opacity="0.35"/>
"""

GLYPHS["speed"] = """
<path d="M154 50 L98 136 L130 136 L118 206 L182 112 L146 112 Z" fill="{b}"/>
<path d="M82 96 L106 128 L82 160" fill="none" stroke="{d}" stroke-width="14"/>
<path d="M56 108 L72 128 L56 148" fill="none" stroke="{d}" stroke-width="10" opacity="0.7"/>
<path d="M148 72 L122 122" fill="none" stroke="{h}" stroke-width="6" opacity="0.6"/>
"""

GLYPHS["strength"] = """
<rect x="88" y="118" width="80" height="20" rx="10" fill="{b}"/>
<rect x="62" y="94" width="26" height="68" rx="11" fill="{b}"/>
<rect x="168" y="94" width="26" height="68" rx="11" fill="{b}"/>
<rect x="44" y="110" width="16" height="36" rx="8" fill="{b}"/>
<rect x="196" y="110" width="16" height="36" rx="8" fill="{b}"/>
<rect x="70" y="106" width="10" height="44" rx="5" fill="{d}" opacity="0.55"/>
<rect x="176" y="106" width="10" height="44" rx="5" fill="{d}" opacity="0.55"/>
<path d="M70 102 L86 102" stroke="{h}" stroke-width="6" opacity="0.7"/>
<path d="M178 102 L194 102" stroke="{h}" stroke-width="6" opacity="0.5"/>
"""

GLYPHS["egg"] = """
<path d="M128 52 C158 52 184 106 184 146 C184 178 158 200 128 200 C98 200 72 178 72 146 C72 106 98 52 128 52 Z" fill="{b}"/>
<path d="M78 138 L96 124 L112 140 L128 124 L144 140 L160 124 L178 138" fill="none" stroke="{d}" stroke-width="10"/>
<circle cx="98" cy="166" r="6" fill="{d}" opacity="0.7"/>
<circle cx="150" cy="172" r="8" fill="{d}" opacity="0.5"/>
<path d="M100 116 C106 92 116 74 128 68" fill="none" stroke="{h}" stroke-width="8" opacity="0.8"/>
"""

GLYPHS["dragon"] = """
<path d="M120 150 C96 144 74 126 62 96 C82 106 96 120 112 132 C104 112 102 92 108 72 C118 94 124 116 130 136 Z" fill="{b}" opacity="0.5"/>
<path d="M88 100 C96 112 104 122 116 130 M98 80 C106 100 112 116 120 130" fill="none" stroke="{d}" stroke-width="4" opacity="0.45"/>
<path d="M102 206 C98 182 106 160 120 144 L154 152 C144 172 146 190 152 206 Z" fill="{b}"/>
<path d="M116 150 C108 132 118 114 136 108 L172 108 C190 108 204 118 212 130 C216 138 212 146 200 148 L174 150 C162 158 146 160 134 156 L122 158 Z" fill="{b}"/>
<path d="M138 110 C122 90 100 76 74 68 C84 92 104 114 128 132 Z" fill="{b}"/>
<path d="M158 108 C148 88 136 72 120 60 C124 84 134 104 148 118 Z" fill="{b}"/>
<path d="M82 78 L96 86 M92 72 L104 80 M108 84 L120 94" stroke="{d}" stroke-width="3" opacity="0.5"/>
<path d="M136 156 L198 152 L196 160 L138 164 Z" fill="{d}"/>
<path d="M132 164 L176 162 C188 162 196 166 198 172 C188 180 174 184 160 182 L140 178 Z" fill="{b}"/>
<path d="M188 156 L194 156 L191 168 Z" fill="{h}"/>
<path d="M172 160 L178 160 L175 170 Z" fill="{h}"/>
<path d="M164 126 C172 118 184 118 190 126 C184 134 172 134 164 126 Z" fill="{d}"/>
<path d="M176 123 L182 125" stroke="{h}" stroke-width="2.5" opacity="0.9"/>
<circle cx="200" cy="140" r="3" fill="{d}"/>
<path d="M158 116 L168 106 L174 114 Z" fill="{d}" opacity="0.7"/>
<path d="M126 134 L144 132" stroke="{d}" stroke-width="5" opacity="0.6"/>
<path d="M136 118 C146 114 156 114 166 116" fill="none" stroke="{h}" stroke-width="5" opacity="0.55"/>
<path d="M104 168 L112 164 L114 174 Z" fill="{d}" opacity="0.7"/>
<path d="M108 158 L100 154 L102 166 Z" fill="{d}" opacity="0.6"/>
<path d="M72 178 C80 172 88 168 96 166" fill="none" stroke="{h}" stroke-width="4" opacity="0.35"/>
"""

GLYPHS["shop"] = """
<rect x="68" y="120" width="120" height="78" rx="14" fill="{b}"/>
<rect x="58" y="82" width="140" height="36" rx="10" fill="{d}"/>
<path d="M58 114 C58 128 72 132 78 120 C84 132 98 132 104 120 C110 132 124 132 130 120 C136 132 150 132 156 120 C162 132 176 132 182 120 C188 132 198 128 198 114 Z" fill="{d}"/>
<rect x="74" y="88" width="18" height="24" rx="6" fill="{b}" opacity="0.9"/>
<rect x="114" y="88" width="18" height="24" rx="6" fill="{b}" opacity="0.9"/>
<rect x="154" y="88" width="18" height="24" rx="6" fill="{b}" opacity="0.9"/>
<path d="M114 198 L114 166 C114 156 122 150 128 150 C134 150 142 156 142 166 L142 198 Z" fill="{d}"/>
<circle cx="88" cy="152" r="12" fill="{d}"/>
<circle cx="168" cy="152" r="12" fill="{d}"/>
<path d="M78 132 L78 188" stroke="{h}" stroke-width="6" opacity="0.35"/>
"""

GLYPHS["castle"] = """
<rect x="106" y="92" width="44" height="104" fill="{b}"/>
<rect x="64" y="116" width="34" height="80" fill="{b}"/>
<rect x="158" y="116" width="34" height="80" fill="{b}"/>
<path d="M128 44 L176 96 L80 96 Z" fill="{d}"/>
<path d="M81 80 L108 112 L54 112 Z" fill="{d}"/>
<path d="M175 80 L202 112 L148 112 Z" fill="{d}"/>
<path d="M114 196 L114 160 C114 152 120 146 128 146 C136 146 142 152 142 160 L142 196 Z" fill="{d}"/>
<rect x="75" y="136" width="12" height="22" rx="6" fill="{d}" opacity="0.8"/>
<rect x="169" y="136" width="12" height="22" rx="6" fill="{d}" opacity="0.8"/>
<path d="M114 102 L114 186" stroke="{h}" stroke-width="6" opacity="0.35"/>
<circle cx="128" cy="76" r="5" fill="{h}" opacity="0.8"/>
"""

GLYPHS["colosseum"] = """
<path d="M56 168 L56 142 C56 104 88 78 128 78 C168 78 200 104 200 142 L200 168 C200 184 186 194 168 194 L88 194 C70 194 56 184 56 168 Z" fill="{b}"/>
<path d="M60 124 C74 104 98 94 128 94 C158 94 182 104 196 124" fill="none" stroke="{d}" stroke-width="7" opacity="0.85"/>
<path d="M78 178 L78 160 A14 14 0 0 1 106 160 L106 178 Z" fill="{d}"/>
<path d="M114 178 L114 160 A14 14 0 0 1 142 160 L142 178 Z" fill="{d}"/>
<path d="M150 178 L150 160 A14 14 0 0 1 178 160 L178 178 Z" fill="{d}"/>
<path d="M92 130 L92 122 A6 6 0 0 1 104 122 L104 130 Z" fill="{d}" opacity="0.75"/>
<path d="M122 130 L122 122 A6 6 0 0 1 134 122 L134 130 Z" fill="{d}" opacity="0.75"/>
<path d="M152 130 L152 122 A6 6 0 0 1 164 122 L164 130 Z" fill="{d}" opacity="0.75"/>
<path d="M66 140 C70 116 88 100 108 94" fill="none" stroke="{h}" stroke-width="6" opacity="0.4"/>
"""

GLYPHS["sword"] = """
{sword}
"""

GLYPHS["shield"] = """
<path d="M128 50 L194 74 L194 128 C194 168 164 194 128 206 C92 194 62 168 62 128 L62 74 Z" fill="{b}"/>
<path d="M128 70 L178 88 L178 128 C178 156 156 178 128 188 C100 178 78 156 78 128 L78 88 Z" fill="none" stroke="{d}" stroke-width="7" opacity="0.85"/>
<circle cx="128" cy="124" r="22" fill="{a}"/>
<circle cx="128" cy="124" r="9" fill="{d}"/>
<path d="M86 92 L86 128 C86 146 94 162 108 174" fill="none" stroke="{h}" stroke-width="6" opacity="0.45"/>
"""

GLYPHS["crown"] = """
<path d="M56 172 L70 90 L104 120 L128 74 L152 120 L186 90 L200 172 Z" fill="{b}"/>
<rect x="56" y="164" width="144" height="30" rx="12" fill="{d}"/>
<circle cx="70" cy="90" r="8" fill="{h}"/>
<circle cx="128" cy="74" r="9" fill="{h}"/>
<circle cx="186" cy="90" r="8" fill="{h}"/>
<circle cx="92" cy="179" r="7" fill="{g}"/>
<circle cx="128" cy="179" r="7" fill="{g}"/>
<circle cx="164" cy="179" r="7" fill="{g}"/>
<path d="M82 100 L74 158" stroke="{h}" stroke-width="5" opacity="0.4"/>
"""

GLYPHS["hatchery"] = """
<path d="M128 56 C150 56 168 100 168 138 C168 166 150 190 128 190 C106 190 88 166 88 138 C88 100 106 56 128 56 Z" fill="{b}"/>
<path d="M92 128 L108 116 L122 130 L136 116 L150 130 L164 118" fill="none" stroke="{d}" stroke-width="8"/>
<path d="M106 96 C112 82 120 72 128 68" fill="none" stroke="{h}" stroke-width="6" opacity="0.65"/>
<path d="M58 152 C58 188 90 206 128 206 C166 206 198 188 198 152 Z" fill="{a}"/>
<path d="M58 152 C88 166 168 166 198 152" fill="none" stroke="{d}" stroke-width="6" opacity="0.6"/>
<path d="M80 168 C84 184 96 196 112 200 M112 166 C114 184 120 196 128 202 M144 166 C142 184 136 196 128 202 M176 168 C172 184 160 196 144 200" fill="none" stroke="{d}" stroke-width="3" opacity="0.4"/>
<path d="M70 180 C92 188 164 188 186 180" fill="none" stroke="{d}" stroke-width="3" opacity="0.35"/>
<path d="M64 152 L50 142 M192 152 L206 142" stroke="{a}" stroke-width="7" stroke-linecap="round"/>
<path d="M68 100 L72 110 L82 114 L72 118 L68 128 L64 118 L54 114 L64 110 Z" fill="{h}" opacity="0.9"/>
<path d="M190 86 L193 94 L201 97 L193 100 L190 108 L187 100 L179 97 L187 94 Z" fill="{h}" opacity="0.8"/>
"""

GLYPHS["treadmill"] = """
<rect x="62" y="132" width="132" height="54" rx="27" fill="none" stroke="{b}" stroke-width="18"/>
<circle cx="82" cy="159" r="11" fill="{d}"/>
<circle cx="174" cy="159" r="11" fill="{d}"/>
<path d="M98 146 L110 172 M122 146 L134 172 M146 146 L158 172" stroke="{d}" stroke-width="5" opacity="0.35"/>
<path d="M128 48 L164 88 L142 88 L142 112 L114 112 L114 88 L92 88 Z" fill="{b}"/>
<path d="M128 60 L148 82" stroke="{h}" stroke-width="5" opacity="0.6"/>
<path d="M44 144 L56 144 M40 160 L52 160 M44 176 L56 176" stroke="{d}" stroke-width="6" opacity="0.65"/>
<path d="M68 146 C72 138 78 134 86 132" fill="none" stroke="{h}" stroke-width="4" opacity="0.4"/>
"""

GLYPHS["habitat"] = """
<path d="M56 176 C56 122 88 84 128 84 C168 84 200 122 200 176 Z" fill="{b}"/>
<path d="M72 176 C72 132 98 100 128 100 C158 100 184 132 184 176 Z" fill="{d}"/>
<rect x="52" y="172" width="152" height="22" rx="11" fill="{d}"/>
<path d="M124 174 L124 160" stroke="{h}" stroke-width="12" opacity="0.9"/>
<path d="M128 102 L154 138 L142 138 L160 162 L96 162 L114 138 L102 138 Z" fill="{a}"/>
<path d="M128 102 L128 160" stroke="{d}" stroke-width="3" opacity="0.35"/>
<circle cx="160" cy="106" r="9" fill="{h}" opacity="0.8"/>
<path d="M70 140 C76 118 90 102 106 94" fill="none" stroke="{h}" stroke-width="6" opacity="0.4"/>
"""

GLYPHS["trophy"] = """
<path d="M84 58 L172 58 L168 104 C166 138 150 156 128 156 C106 156 90 138 88 104 Z" fill="{b}"/>
<path d="M84 70 C56 70 50 106 80 118" fill="none" stroke="{d}" stroke-width="11"/>
<path d="M172 70 C200 70 206 106 176 118" fill="none" stroke="{d}" stroke-width="11"/>
<rect x="120" y="154" width="16" height="26" fill="{d}"/>
<rect x="94" y="178" width="68" height="16" rx="8" fill="{d}"/>
<rect x="84" y="192" width="88" height="12" rx="6" fill="{b}"/>
<path d="M128 76 L134 90 L148 92 L138 102 L140 116 L128 110 L116 116 L118 102 L108 92 L122 90 Z" fill="{h}" opacity="0.9"/>
<path d="M94 72 L94 100" stroke="{h}" stroke-width="6" opacity="0.5"/>
"""

GLYPHS["map"] = """
<path d="M54 74 L100 56 L156 76 L202 58 L202 188 L156 204 L100 184 L54 202 Z" fill="{b}"/>
<path d="M100 56 L100 184 M156 76 L156 204" stroke="{d}" stroke-width="4" opacity="0.55"/>
<path d="M74 170 C96 146 110 152 128 130 C146 108 158 114 174 96" fill="none" stroke="{d}" stroke-width="6" stroke-dasharray="2 13" opacity="0.9"/>
<circle cx="176" cy="92" r="10" fill="{a}"/>
<path d="M176 100 L168 116 L184 116 Z" fill="{a}"/>
<path d="M66 84 L66 188" stroke="{h}" stroke-width="5" opacity="0.3"/>
"""

GLYPHS["settings"] = """
{gear}
"""

GLYPHS["music"] = """
<path d="M112 84 L166 74 L166 100 L112 110 Z" fill="{b}"/>
<rect x="106" y="84" width="12" height="82" rx="6" fill="{b}"/>
<rect x="160" y="74" width="12" height="82" rx="6" fill="{b}"/>
<circle cx="96" cy="166" r="15" fill="{b}"/>
<circle cx="150" cy="156" r="15" fill="{b}"/>
<path d="M118 92 L160 84" stroke="{h}" stroke-width="5" opacity="0.6"/>
"""

GLYPHS["sound"] = """
<path d="M56 106 L92 106 L134 74 L134 182 L92 150 L56 150 Z" fill="{b}"/>
<path d="M150 98 A38 38 0 0 1 150 158" fill="none" stroke="{b}" stroke-width="12"/>
<path d="M166 82 A58 58 0 0 1 166 174" fill="none" stroke="{d}" stroke-width="10" opacity="0.85"/>
<path d="M76 120 L76 136" stroke="{h}" stroke-width="7" opacity="0.5"/>
"""

GLYPHS["close"] = """
<path d="M78 78 L178 178 M178 78 L78 178" fill="none" stroke="{b}" stroke-width="26"/>
<path d="M88 84 L124 120" fill="none" stroke="{h}" stroke-width="6" opacity="0.5"/>
"""

GLYPHS["check"] = """
<path d="M58 130 L102 174 L198 70" fill="none" stroke="{b}" stroke-width="28"/>
<path d="M72 128 L104 160" fill="none" stroke="{h}" stroke-width="6" opacity="0.6"/>
"""

GLYPHS["lock"] = """
<path d="M86 116 L86 92 C86 68 104 52 128 52 C152 52 170 68 170 92 L170 116" fill="none" stroke="{d}" stroke-width="18"/>
<rect x="62" y="110" width="132" height="96" rx="24" fill="{b}"/>
<circle cx="128" cy="148" r="13" fill="{d}"/>
<rect x="120" y="148" width="16" height="30" rx="8" fill="{d}"/>
<path d="M76 128 L76 186" stroke="{h}" stroke-width="6" opacity="0.4"/>
"""

GLYPHS["star"] = """
{poly}
<path d="M128 104 L136 120 L154 122 L140 134 L144 152 L128 142 L112 152 L116 134 L102 122 L120 120 Z" fill="{a}" opacity="0.45"/>
<path d="M110 108 L116 122" stroke="{h}" stroke-width="6" opacity="0.55" fill="none"/>
"""

GLYPHS["fire"] = """
<path d="M128 50 C150 88 180 108 180 142 C180 174 157 196 128 196 C99 196 76 174 76 142 C76 118 90 102 104 86 C104 110 112 120 122 122 C114 96 118 72 128 50 Z" fill="{b}"/>
<path d="M128 112 C141 134 154 146 154 160 C154 178 142 188 128 188 C114 188 102 178 102 160 C102 146 115 134 128 112 Z" fill="{a}"/>
<path d="M118 152 C120 142 124 136 128 128" stroke="{h}" stroke-width="5" opacity="0.75" fill="none"/>
"""

GLYPHS["water"] = """
<path d="M128 50 C158 98 180 124 180 150 C180 178 157 198 128 198 C99 198 76 178 76 150 C76 124 98 98 128 50 Z" fill="{b}"/>
<path d="M94 154 C104 142 114 164 128 154 C142 144 152 166 162 154" fill="none" stroke="{a}" stroke-width="9"/>
<path d="M110 148 C110 132 118 120 126 104" stroke="{h}" stroke-width="6" opacity="0.55" fill="none"/>
"""

GLYPHS["nature"] = """
<path d="M198 56 C198 56 202 138 152 172 C120 194 78 188 62 172 C46 156 44 118 78 96 C112 74 198 56 198 56 Z" fill="{b}"/>
<path d="M62 186 C92 154 124 126 166 94" fill="none" stroke="{d}" stroke-width="10"/>
<path d="M98 154 C120 140 140 120 158 100" fill="none" stroke="{h}" stroke-width="5" opacity="0.5"/>
<path d="M124 128 C120 112 124 98 132 88" fill="none" stroke="{d}" stroke-width="5" opacity="0.6"/>
"""

GLYPHS["ice"] = """
{snow}
<path d="M128 128 L128 52" stroke="{h}" stroke-width="5" opacity="0.55"/>
"""

GLYPHS["storm"] = """
<path d="M62 152 C42 152 34 134 40 116 C46 98 66 92 80 98 C84 72 106 58 128 66 C146 50 176 58 184 82 C204 84 214 102 206 120 C200 138 184 148 164 148 L164 152 Z" fill="{b}"/>
<path d="M136 130 L104 186 L128 186 L116 214 L160 164 L134 164 Z" fill="{a}"/>
<path d="M70 108 C76 96 88 90 98 90" fill="none" stroke="{h}" stroke-width="5" opacity="0.5"/>
"""

GLYPHS["shadow"] = """
<path d="M128 58 A68 68 0 1 0 128 194 A58 58 0 1 1 128 58 Z" fill="{b}"/>
<path d="M168 78 L172 90 L184 94 L172 98 L168 110 L164 98 L152 94 L164 90 Z" fill="{a}"/>
<path d="M190 140 L193 148 L201 151 L193 154 L190 162 L187 154 L179 151 L187 148 Z" fill="{a}" opacity="0.8"/>
<path d="M74 100 C86 84 100 76 116 72" stroke="{h}" stroke-width="5" opacity="0.4" fill="none"/>
"""

GLYPHS["light"] = """
{rays}
<circle cx="128" cy="128" r="40" fill="{b}"/>
<circle cx="128" cy="128" r="22" fill="{a}"/>
<path d="M106 108 C112 98 120 92 130 90" stroke="{h}" stroke-width="5" opacity="0.6" fill="none"/>
"""

GLYPHS["crystal"] = """
<path d="M70 108 L96 108 L90 178 L66 168 Z" fill="{a}"/>
<path d="M160 96 L184 108 L190 172 L164 164 Z" fill="{a}" opacity="0.85"/>
<path d="M128 44 L166 106 L152 198 L104 198 L90 106 Z" fill="{b}"/>
<path d="M128 44 L166 106 L152 198 L128 198 Z" fill="{d}" opacity="0.4"/>
<path d="M112 120 L106 176" stroke="{h}" stroke-width="5" opacity="0.55"/>
<path d="M74 118 L80 160" stroke="{h}" stroke-width="4" opacity="0.5"/>
"""

GLYPHS["venom"] = """
<path d="M110 52 L146 52 L146 84 L172 148 C182 174 164 198 136 198 L120 198 C92 198 74 174 84 148 L110 84 Z" fill="{b}"/>
<rect x="104" y="48" width="48" height="14" rx="7" fill="{a}"/>
<path d="M92 154 C104 146 120 166 132 154 C144 142 158 160 168 152 L174 170 C178 186 162 194 146 194 L112 194 C96 194 82 186 88 168 Z" fill="{d}" opacity="0.55"/>
<circle cx="112" cy="168" r="7" fill="{h}" opacity="0.85"/>
<circle cx="142" cy="176" r="5" fill="{h}" opacity="0.7"/>
<circle cx="150" cy="160" r="4" fill="{h}" opacity="0.6"/>
<path d="M118 94 L118 130" stroke="{h}" stroke-width="5" opacity="0.4"/>
"""

GLYPHS["cosmos"] = """
<ellipse cx="128" cy="136" rx="84" ry="26" fill="none" stroke="{a}" stroke-width="10" opacity="0.5"/>
<circle cx="128" cy="130" r="50" fill="{b}"/>
<path d="M82 116 C102 106 154 106 174 116" fill="none" stroke="{d}" stroke-width="9" opacity="0.6"/>
<path d="M86 146 C108 156 148 156 170 146" fill="none" stroke="{d}" stroke-width="7" opacity="0.4"/>
<path d="M44 136 A84 26 0 0 0 212 136" fill="none" stroke="{a}" stroke-width="10"/>
<path d="M196 68 L200 78 L210 82 L200 86 L196 96 L192 86 L182 82 L192 78 Z" fill="{h}"/>
<path d="M62 72 L65 79 L72 82 L65 85 L62 92 L59 85 L52 82 L59 79 Z" fill="{h}" opacity="0.85"/>
<path d="M106 104 C114 96 124 92 134 92" stroke="{h}" stroke-width="4" opacity="0.5" fill="none"/>
"""

# ------------------------------------------------------- generated shapes ----
def gear_svg():
    # single closed outline: 8 trapezoid teeth merged into the rim
    pts = []
    for i in range(8):
        a0 = i * 45
        for da, r in ((-22, 56), (-13, 76), (13, 76), (22, 56)):
            ang = math.radians(a0 + da)
            pts.append((128 + r * math.cos(ang), 128 + r * math.sin(ang)))
    d = "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + " Z"
    return (f'<path d="{d}" fill="{{b}}"/>\n'
            f'<circle cx="128" cy="128" r="30" fill="{{d}}"/>\n'
            f'<circle cx="128" cy="128" r="14" fill="{{b}}" opacity="0.9"/>\n'
            f'<path d="M96 94 C102 84 112 78 122 76" fill="none" stroke="{{h}}" stroke-width="6" opacity="0.55"/>')


def sword_svg():
    ang = math.radians(-42)

    def rp(x, y):
        dx, dy = x - 128, y - 128
        return (128 + dx * math.cos(ang) - dy * math.sin(ang),
                128 + dx * math.sin(ang) + dy * math.cos(ang))

    def poly(points, fill):
        p = " ".join(f"{x:.1f},{y:.1f}" for x, y in (rp(*pt) for pt in points))
        return f'<polygon points="{p}" fill="{fill}"/>'

    blade = poly([(128, 40), (148, 70), (148, 150), (128, 166), (108, 150), (108, 70)], "{b}")
    guard = poly([(86, 152), (170, 152), (170, 168), (86, 168)], "{a}")
    grip = poly([(120, 168), (136, 168), (136, 204), (120, 204)], "{a}")
    fx, fy = rp(128, 58)
    tx, ty = rp(128, 146)
    hx, hy = rp(118, 68)
    kx, ky = rp(118, 140)
    px, py = rp(128, 208)
    return "\n".join([
        blade,
        f'<path d="M{fx:.1f} {fy:.1f} L{tx:.1f} {ty:.1f}" stroke="{{d}}" stroke-width="6" opacity="0.5" fill="none"/>',
        guard, grip,
        f'<circle cx="{px:.1f}" cy="{py:.1f}" r="11" fill="{{a}}"/>',
        f'<path d="M{hx:.1f} {hy:.1f} L{kx:.1f} {ky:.1f}" stroke="{{h}}" stroke-width="5" opacity="0.6" fill="none"/>',
    ])


def star_svg():
    pts = []
    cx, cy = 128, 126
    for i in range(10):
        ang = math.radians(-90 + i * 36)
        r = 78 if i % 2 == 0 else 34
        pts.append(f"{cx + r * math.cos(ang):.1f},{cy + r * math.sin(ang):.1f}")
    return f'<polygon points="{" ".join(pts)}" fill="{{b}}"/>'


def snow_svg():
    parts = []
    cx, cy = 128, 128
    for i in range(6):
        a = math.radians(i * 60)
        x2, y2 = cx + 66 * math.cos(a), cy + 66 * math.sin(a)
        parts.append(f'<path d="M{cx} {cy} L{x2:.1f} {y2:.1f}" stroke="{{b}}" stroke-width="13" fill="none"/>')
        # two branch twigs at 60% of each spoke
        bx, by = cx + 40 * math.cos(a), cy + 40 * math.sin(a)
        for side in (-1, 1):
            ba = a + side * math.radians(52)
            tx, ty = bx + 22 * math.cos(ba), by + 22 * math.sin(ba)
            parts.append(f'<path d="M{bx:.1f} {by:.1f} L{tx:.1f} {ty:.1f}" stroke="{{b}}" stroke-width="10" fill="none"/>')
    parts.append('<path d="M128 100 L152 114 L152 142 L128 156 L104 142 L104 114 Z" fill="{a}" opacity="0.45"/>')
    return "\n".join(parts)


def sun_svg():
    parts = []
    for i in range(8):
        a = math.radians(i * 45)
        r1, r2 = 54, 76
        x1, y1 = 128 + r1 * math.cos(a), 128 + r1 * math.sin(a)
        x2, y2 = 128 + r2 * math.cos(a), 128 + r2 * math.sin(a)
        parts.append(f'<path d="M{x1:.1f} {y1:.1f} L{x2:.1f} {y2:.1f}" stroke="{{b}}" stroke-width="14" fill="none"/>')
    return "\n".join(parts)


GLYPHS["settings"] = GLYPHS["settings"].replace("{gear}", gear_svg())
GLYPHS["star"] = GLYPHS["star"].replace("{poly}", star_svg())
GLYPHS["ice"] = GLYPHS["ice"].replace("{snow}", snow_svg())
GLYPHS["light"] = GLYPHS["light"].replace("{rays}", sun_svg())
GLYPHS["sword"] = GLYPHS["sword"].replace("{sword}", sword_svg())

# ------------------------------------------------------------- palette ----
def hx(c):
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))


def to_hex(rgb):
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(v))) for v in rgb)


def blend(a, b, t):
    return to_hex(tuple(hx(a)[i] * (1 - t) + hx(b)[i] * t for i in range(3)))


# names / accents -------------------------------------------------------------
icon("coin",     "#F5C451", "#B57C14", IVORY, "#FFF3C9")
icon("essence",  "#A879FF", "#5B3AA8", "#E7D9FF", "#D9C6FF")
icon("shard",    "#54C8FF", "#1B6FA8", "#DFF4FF", "#8CE6FF")
icon("speed",    "#54C8FF", "#1B6FA8", "#E8F8FF", "#8CE6FF")
icon("strength", "#FF7A59", "#A83A1C", "#FFE0D4", "#FFB13D")
icon("egg",      "#FFF3C9", "#D9A25C", "#FFFFFF", "#F5C451")
icon("dragon",   "#43D6A0", "#1F7A5C", "#D8FFF1", "#F5C451")
icon("shop",     "#F5C451", "#A66A12", "#FFF3C9", "#FF7A59")
icon("castle",   "#E8E3D2", "#7E8CB8", "#FFFFFF", "#F5C451")
icon("colosseum","#FF7A59", "#A83A1C", "#FFE3D9", "#F5C451")
icon("sword",    "#DDE6F2", "#7E8CB8", "#FFFFFF", "#F5C451")
icon("shield",   "#43D6A0", "#1F7A5C", "#D8FFF1", "#F5C451")
icon("crown",    "#F5C451", "#A66A12", "#FFF3C9", "#FFB13D", CORAL)
icon("hatchery", "#FF86B8", "#A64A78", "#FFE3EF", "#F5C451")
icon("treadmill","#54C8FF", "#1B6FA8", "#E8F8FF", "#8CE6FF")
icon("habitat",  "#43D6A0", "#1F7A5C", "#D8FFF1", "#FFC44D")
icon("trophy",   "#F5C451", "#A66A12", "#FFF3C9", "#FFB13D")
icon("map",      "#EAD9A8", "#8C6743", "#FFF8E6", "#FF7A59")
icon("settings", "#C6CBE0", "#5C6588", "#FFFFFF", "#F5C451")
icon("music",    "#A879FF", "#5B3AA8", "#E7D9FF", "#FF86B8")
icon("sound",    "#54C8FF", "#1B6FA8", "#E8F8FF", "#8CE6FF")
icon("close",    "#FF4E4E", "#9E1B2E", "#FFD8D8", "#FFB13D")
icon("check",    "#43D6A0", "#1F7A5C", "#D8FFF1", "#F5C451")
icon("lock",     "#F5C451", "#A66A12", "#FFF3C9", "#C6CBE0")
icon("star",     "#FFB13D", "#A66A12", "#FFF3C9", "#F5C451")
icon("fire",     "#FF7138", "#A83A1C", "#FFF3C9", "#FFC24D")
icon("water",    "#37B7E8", "#0D3C6E", "#E8FBFF", "#78F0E1")
icon("nature",   "#57CC6A", "#25602F", "#E4FFD0", "#C8F06B")
icon("ice",      "#A9E7FF", "#4D7EC9", "#FFFFFF", "#E8FBFF")
icon("storm",    "#8B7BFF", "#2B1C63", "#F4E455", "#F4E455")
icon("shadow",   "#6D4BB5", "#201432", "#B18CFF", "#B18CFF")
icon("light",    "#FFC44D", "#A66A12", "#FFF0A6", "#FFF0A6")
icon("crystal",  "#FF86D8", "#6A2D8F", "#FFFFFF", "#8CF4FF")
icon("venom",    "#B6F04A", "#4A7C2B", "#F2FFD0", "#E8FF9A")
icon("cosmos",   "#A98BFF", "#15133F", "#FFF3C9", "#FF9EE8")

# ---------------------------------------------------------------- build ----
def plate_svg(meta, name):
    accent = meta["tint"]
    p1 = blend(accent, INK, 0.78)
    p2 = blend(accent, "#0A0E1C", 0.9)
    rim = "#FFE9C7"
    return f"""
<defs>
<linearGradient id="plate" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="{p1}"/>
  <stop offset="1" stop-color="{p2}"/>
</linearGradient>
<clipPath id="plateClip"><rect x="14" y="14" width="228" height="228" rx="54"/></clipPath>
</defs>
<rect x="18" y="22" width="228" height="228" rx="54" fill="#05070F" opacity="0.35"/>
<rect x="14" y="14" width="228" height="228" rx="54" fill="url(#plate)"/>
<g clip-path="url(#plateClip)">
  <ellipse cx="128" cy="118" rx="94" ry="86" fill="{accent}" opacity="0.16"/>
  <path d="M26 92 C50 46 94 26 148 26 L200 26 C220 26 230 40 230 60 L230 78 C160 62 92 86 32 136 Z" fill="#FFFFFF" opacity="0.07"/>
  <path d="M14 196 C60 214 96 208 128 200 C164 192 200 196 242 214 L242 242 L14 242 Z" fill="#05070F" opacity="0.18"/>
</g>
<rect x="14" y="14" width="228" height="228" rx="54" fill="none" stroke="{rim}" stroke-width="2" opacity="0.5"/>
<rect x="20" y="20" width="216" height="216" rx="49" fill="none" stroke="{accent}" stroke-width="2" opacity="0.28"/>
"""


def svg_for(name):
    meta = ICONS[name]
    glyph = GLYPHS[name]
    base = glyph.replace("{b}", meta["b"]).replace("{d}", meta["d"]) \
                .replace("{h}", meta["h"]).replace("{a}", meta["a"]) \
                .replace("{g}", meta["g"]).replace("{o}", "#2E1D14")
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
{plate_svg(meta, name)}
<g stroke="#2E1D14" stroke-width="3" stroke-linejoin="round" stroke-linecap="round">
  {base}
</g>
</svg>
"""


def main():
    for d in (SVG_DIR, PNG256, PNG64):
        os.makedirs(d, exist_ok=True)
    names = sorted(ICONS.keys())
    for name in names:
        svg = svg_for(name)
        sp = os.path.join(SVG_DIR, name + ".svg")
        with open(sp, "w") as f:
            f.write(svg)
        p256 = os.path.join(PNG256, name + ".png")
        # 4x supersample: smooths the plate gradient and glyph antialiasing
        subprocess.run(["magick", "-background", "none", "-density", "384", sp,
                        "-resize", "256x256", "-depth", "8", "-strip", p256], check=True)
        subprocess.run(["magick", p256, "-filter", "Lanczos", "-resize", "64x64",
                        "-depth", "8", "-strip", os.path.join(PNG64, name + ".png")], check=True)
    print(f"wrote {len(names)} icons x2 sizes")
    # manifest -------------------------------------------------------------
    entries = []
    for name in names:
        m = ICONS[name]
        entries.append({
            "name": name,
            "png_256": f"assets/icons/png/256/{name}.png",
            "png_64": f"assets/icons/png/64/{name}.png",
            "svg_source": f"assets/icons/svg/{name}.svg",
            "dominant_colors": [m["b"], m["d"], m["h"]],
            "intended_ui_size": "64px HUD/button default; 256px source for shop cards, tooltips and store art",
        })
    manifest = {
        "set": "Dragon Kingdom UI Icons",
        "version": "1.0.0",
        "count": len(names),
        "canvas": "256x256 transparent PNG source, 64x64 derived",
        "style": {
            "grid": "232px rounded back plate, 54px corner radius, 24px optical margin",
            "strokes": "20-28px main strokes, rounded caps and joins, 3px warm-dark keyline",
            "fill": "two-tone accent + dark shade, tinted navy back plate, one sheen wedge, one glyph highlight",
            "palette_source": "docs/ART_DIRECTION.md master palette + element palettes",
        },
        "rbxasset_note": "Upload is NOT performed. These are local PNG sources. If uploaded later to Roblox, reference them as rbxassetid://<id-after-upload>; no asset IDs exist yet.",
        "icons": entries,
    }
    with open(os.path.join(ROOT, "ICON_MANIFEST.json"), "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
