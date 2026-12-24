#!/usr/bin/env python3
"""Writes the sample documents for screenshots:

    python3 make_samples.py        (macOS: draws the pictures with svg_to_png.swift)

lake_study.docx  a scientific paper: two columns, charts, table, footnotes
skyfest.docx     a colourful brochure: pictures, coloured tables

Lake, festival, people and places are invented; the charts and the table show
the values of the model described in the text. Only things that wxoffice can
show are used (pictures in the text, fonts with metric compatible free ones).
"""
import math, os, random, struct, subprocess, sys, tempfile, zipfile
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
TMP = tempfile.mkdtemp()

# ---------------------------------------------------------------- pictures

def render(pictures):
    """name -> (width in pixels, svg); returns name -> PNG bytes"""
    tool = os.path.join(TMP, 'svg_to_png')
    subprocess.run(['swiftc', os.path.join(HERE, 'svg_to_png.swift'), '-o', tool], check=True)
    result = {}
    for name, (width, svg) in pictures.items():
        path = os.path.join(TMP, name + '.svg')
        open(path, 'w').write(svg)
        subprocess.run([tool, str(width), path], check=True)
        result[name] = open(path[:-3] + 'png', 'rb').read()
    return result

def svg(w, h, body, defs=''):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f'<defs>{defs}</defs>{body}</svg>')

def gradient(name, *stops):
    return (f'<linearGradient id="{name}" x1="0" y1="0" x2="0" y2="1">' +
            ''.join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops) + '</linearGradient>')

# --------------------------------------------------------------- the model

T_DEEP, T_MAX, T_PEAK, T_WIDTH, THICKNESS = 4.3, 19.0, 7.9, 2.2, 1.6
MONTHS = {4: 'April', 5: 'May', 6: 'June', 7: 'July', 8: 'August', 9: 'September', 10: 'October', 11: 'November'}

def surface(t): return T_DEEP + (T_MAX - T_DEEP) * math.exp(-((t - T_PEAK) / T_WIDTH) ** 2)
def thermocline(t): return 3.0 + 1.1 * (t - 4)
def temperature(z, t):
    f = lambda d: 1 / (1 + math.exp((d - thermocline(t)) / THICKNESS))
    return T_DEEP + (surface(t) - T_DEEP) * f(z) / f(0)
def density(T): return 1000 * (1 - (T + 288.9414) / (508929.2 * (T + 68.12963)) * (T - 3.9863) ** 2)
def stability(t):
    best = (0, 0)
    for i in range(1, 2500):
        z = i / 100
        d = (density(temperature(z + .01, t)) - density(temperature(z - .01, t))) / .02
        best = max(best, (9.81 / density(temperature(z, t)) * d, z))
    return best

INK, INK2, GRID, AXIS = '#191919', '#666666', '#e7e7e7', '#c2c2c2'
def text(x, y, s, size=13, anchor='start', fill=INK2, more=''):
    return f'<text x="{x}" y="{y}" font-family="Arial" font-size="{size}" text-anchor="{anchor}" fill="{fill}" {more}>{s}</text>'

def chart_profiles():
    x0, y0, w, h = 52, 44, 392, 290
    X = lambda T: x0 + (T - 4) / 16 * w
    Y = lambda z: y0 + z / 25 * h
    b = ''
    for T in range(4, 21, 4):
        b += f'<line x1="{X(T)}" y1="{y0}" x2="{X(T)}" y2="{y0+h}" stroke="{GRID}"/>' + text(X(T), y0 + h + 18, T, anchor='middle')
    for z in range(0, 26, 5):
        b += f'<line x1="{x0}" y1="{Y(z)}" x2="{x0+w}" y2="{Y(z)}" stroke="{AXIS if z == 0 else GRID}"/>' + text(x0 - 8, Y(z) + 4, z, anchor='end')
    b += text(x0 + w / 2, y0 + h + 38, 'Water temperature (°C)', anchor='middle')
    b += text(0, 0, 'Depth (m)', anchor='middle', more=f'transform="translate(16 {y0+h/2}) rotate(-90)"')
    for t, colour in ((5, '#257de0'), (6, '#f47230'), (8, '#00b894'), (10, '#f2a600')):
        # October lies on June at the surface: its label goes to the left
        points = ' '.join(f'{X(temperature(z / 5, t)):.1f},{Y(z / 5):.1f}' for z in range(126))
        b += f'<polyline points="{points}" fill="none" stroke="{colour}" stroke-width="2.5" stroke-linejoin="round"/>'
        x = X(surface(t))
        b += f'<circle cx="{x}" cy="{y0}" r="4.5" fill="{colour}" stroke="#ffffff" stroke-width="1.5"/>'
        dx = {10: -8, 6: 8}.get(t, 0)
        b += text(x + dx, y0 - 14, MONTHS[t], anchor={10: 'end', 6: 'start'}.get(t, 'middle'), fill=INK)
    return svg(460, 384, f'<rect width="460" height="384" fill="#ffffff"/>{b}')

def chart_stability():
    x0, y0, w, h, top = 44, 22, 404, 200, 3
    b = ''
    for v in range(top + 1):
        y = y0 + h - v / top * h
        b += f'<line x1="{x0}" y1="{y:.1f}" x2="{x0+w}" y2="{y:.1f}" stroke="{AXIS if v == 0 else GRID}"/>' + text(x0 - 8, y + 4, v, anchor='end')
    slot = w / len(MONTHS)
    values = {t: stability(t)[0] * 1000 for t in MONTHS}
    for i, t in enumerate(MONTHS):
        x, bar = x0 + (i + .5) * slot, values[t] / top * h
        k = min(4, bar)
        b += f'<path d="M{x-14},{y0+h} V{y0+h-bar+k:.1f} Q{x-14},{y0+h-bar:.1f} {x-14+k},{y0+h-bar:.1f} H{x+14-k} Q{x+14},{y0+h-bar:.1f} {x+14},{y0+h-bar+k:.1f} V{y0+h} Z" fill="#257de0"/>'
        b += text(x, y0 + h + 18, MONTHS[t][:3], anchor='middle')
        if values[t] == max(values.values()): b += text(x, y0 + h - bar - 7, f'{values[t]:.2f}', anchor='middle', fill=INK)
    b += text(0, 0, 'N² (0.001 / s²)', anchor='middle', more=f'transform="translate(14 {y0+h/2}) rotate(-90)"')
    return svg(460, 250, f'<rect width="460" height="250" fill="#ffffff"/>{b}')

RAMP = ['#cce3fd', '#b6d5f8', '#9dc8f7', '#84b9f3', '#6aabf1', '#519ced', '#338ced', '#257de0', '#2370cd', '#1b64be', '#1757ac', '#0f4a96', '#0e3d7e']
def ramp(v):
    v = max(0, min(.9999, v)) * (len(RAMP) - 1)
    i = int(v)
    a, c = ([int(RAMP[k][j:j + 2], 16) for j in (1, 3, 5)] for k in (i, i + 1))
    return '#' + ''.join(f'{round(p + (q - p) * (v - i)):02x}' for p, q in zip(a, c))

def chart_season():
    x0, y0, w, h, nx, nz = 56, 14, 780, 226, 195, 75
    b = ''
    for i in range(nx):
        t = 4 + 7 * (i + .5) / nx
        for k in range(nz):
            T = temperature(25 * (k + .5) / nz, t)
            b += f'<rect x="{x0+i*w/nx:.2f}" y="{y0+k*h/nz:.2f}" width="{w/nx+.6:.2f}" height="{h/nz+.6:.2f}" fill="{ramp((T-4)/15)}"/>'
    line = ' '.join(f'{x0+i*w/60:.1f},{y0+thermocline(4+7*i/60)/25*h:.1f}' for i in range(61))
    b += f'<polyline points="{line}" fill="none" stroke="#ffffff" stroke-width="2" stroke-dasharray="7 5"/>'
    # on the dark part of August
    b += text(x0 + w * .60, y0 + 62, 'thermocline', 14, fill='#ffffff')
    for m in range(4, 12):
        x = x0 + (m - 4) / 7 * w
        b += f'<line x1="{x}" y1="{y0+h}" x2="{x}" y2="{y0+h+5}" stroke="{AXIS}"/>' + text(x, y0 + h + 20, MONTHS[m][:3], anchor='middle')
    for z in range(0, 26, 5):
        b += text(x0 - 8, y0 + z / 25 * h + 4, z, anchor='end')
    b += text(0, 0, 'Depth (m)', anchor='middle', more=f'transform="translate(18 {y0+h/2}) rotate(-90)"')
    for k in range(60):
        b += f'<rect x="{x0+w+26}" y="{y0+k*h/60:.2f}" width="14" height="{h/60+.6:.2f}" fill="{ramp(1-(k+.5)/60)}"/>'
    for T in (4, 9, 14, 19):
        b += text(x0 + w + 46, y0 + h - (T - 4) / 15 * h + (10 if T == 19 else 0 if T == 4 else 4), f'{T} °C')
    return svg(930, 268, f'<rect width="930" height="268" fill="#ffffff"/>{b}')

ENVELOPE = 'M0,-50 C30,-50 45,-30 45,-8 C45,18 18,35 8,48 L-8,48 C-18,35 -45,18 -45,-8 C-45,-30 -30,-50 0,-50 Z'
def balloon(x, y, s, colours, glow=False):
    b = f'<g transform="translate({x} {y}) scale({s})">'
    for i, f in enumerate((1, .74, .44, .15)):
        b += f'<path d="{ENVELOPE}" transform="scale({f} 1)" fill="{colours[i % len(colours)]}"/>'
    # light from the left, shade on the right
    b += f'<path d="M0,-50 C30,-50 45,-30 45,-8 C45,18 18,35 8,48 L4,48 C16,30 32,14 32,-10 C32,-32 18,-47 0,-50 Z" fill="#000000" fill-opacity="0.14"/>'
    b += '<ellipse cx="-20" cy="-22" rx="7" ry="15" fill="#ffffff" fill-opacity="0.28" transform="rotate(18 -20 -22)"/>'
    if glow:
        b += '<circle cx="0" cy="20" r="46" fill="url(#fire)"/>'
    b += '<path d="M-7,48 L-5,60 M7,48 L5,60" stroke="#5a3a22" stroke-width="1"/><rect x="-7" y="59" width="14" height="10" rx="2" fill="#7a4a26"/>'
    return b + '</g>'

def ridge(seed, y, height, w, base, colour, steps=9):
    r = random.Random(seed)
    p = [(i * w / steps, y - r.random() * height) for i in range(steps + 1)]
    d = f'M0,{base} L0,{p[0][1]:.0f} '
    for (xa, ya), (xb, yb) in zip(p, p[1:]):
        m = (xa + xb) / 2
        d += f'C{m:.0f},{ya:.0f} {m:.0f},{yb:.0f} {xb:.0f},{yb:.0f} '
    return f'<path d="{d}L{w},{base} Z" fill="{colour}"/>'

SETS = [('#e63946', '#ffd166'), ('#7b2cbf', '#ff9e00', '#ffd6ff'), ('#0077b6', '#ffffff'), ('#2a9d8f', '#f4f1de', '#e9c46a'),
        ('#ff006e', '#ffbe0b'), ('#3a86ff', '#ffbe0b', '#fb5607'), ('#d00000', '#ffffff', '#1d3557')]

def picture_hero():
    w, h = 1800, 1000
    defs = gradient('sky', (0, '#3d348b'), (.35, '#b5478f'), (.65, '#ff7a5c'), (1, '#ffd27a'))
    defs += '<radialGradient id="sun"><stop offset="0" stop-color="#fff6cf"/><stop offset="0.25" stop-color="#ffe59a" stop-opacity="0.9"/><stop offset="1" stop-color="#ffd27a" stop-opacity="0"/></radialGradient>'
    b = f'<rect width="{w}" height="{h}" fill="url(#sky)"/><circle cx="1180" cy="690" r="330" fill="url(#sun)"/><circle cx="1180" cy="690" r="62" fill="#fffbe6"/>'
    for x, y, s in ((210, 130, 1.1), (900, 150, .9), (1560, 200, 1.2)):
        b += f'<g fill="#ffffff" fill-opacity="0.30" transform="translate({x} {y}) scale({s})"><ellipse cx="0" cy="0" rx="120" ry="16"/><ellipse cx="-30" cy="-14" rx="52" ry="18"/><ellipse cx="40" cy="-10" rx="44" ry="14"/></g>'
    b += ridge(4, 780, 170, w, h, '#a3477f') + ridge(9, 850, 130, w, h, '#74377a') + ridge(12, 920, 90, w, h, '#472a63', 7)
    for x, y, s, c in ((985, 400, .6, 6), (1400, 470, .8, 3), (610, 560, .85, 2), (1070, 180, .9, 1), (300, 320, 2.9, 0),
                       (770, 270, 1.75, 5), (1610, 420, 2.4, 4), (1310, 210, 1.35, 2), (480, 740, 1.1, 3)):
        b += balloon(x, y, s, SETS[c])
    picture = svg(w, h, b + ridge(21, 980, 60, w, h, '#2b1b45', 6), defs)
    return picture.replace('height="1000" viewBox="0 0 1800 1000"', 'height="860" viewBox="0 70 1800 860"')

def picture_night():
    w, h = 1800, 700
    r = random.Random(5)
    defs = gradient('night', (0, '#0b1040'), (.7, '#3b2a78'), (1, '#8a4a9c')) + gradient('lake', (0, '#5a3a8c'), (1, '#141448'))
    defs += '<radialGradient id="fire"><stop offset="0" stop-color="#fff3b0" stop-opacity="0.95"/><stop offset="0.5" stop-color="#ffb703" stop-opacity="0.45"/><stop offset="1" stop-color="#ffb703" stop-opacity="0"/></radialGradient>'
    b = f'<rect width="{w}" height="{h}" fill="url(#night)"/>'
    for _ in range(190):
        b += f'<circle cx="{r.random()*w:.0f}" cy="{r.random()*330:.0f}" r="{.8+r.random()*1.8:.1f}" fill="#ffffff" fill-opacity="{.35+r.random()*.6:.2f}"/>'
    b += '<circle cx="1530" cy="100" r="44" fill="#fdf3c8"/><circle cx="1512" cy="90" r="40" fill="#1a1a52"/>'
    b += ridge(31, 500, 130, w, 540, '#241a55')
    b += f'<rect y="535" width="{w}" height="{h-535}" fill="url(#lake)"/>'
    row = [(170, 1.9, 4), (430, 2.3, 0), (720, 1.8, 2), (980, 2.4, 5), (1270, 1.9, 3), (1560, 2.2, 1)]
    for x, s, c in row:
        y = 538 - 69 * s
        b += f'<ellipse cx="{x}" cy="590" rx="{30*s:.0f}" ry="50" fill="#ffc94d" fill-opacity="0.20"/>'
        for k in range(5):
            b += f'<rect x="{x-(24-3*k)*s:.0f}" y="{556+k*22}" width="{(48-6*k)*s:.0f}" height="5" rx="2" fill="#ffd166" fill-opacity="{.55-.09*k:.2f}"/>'
        b += balloon(x, y, s, SETS[c], glow=True)
    return svg(w, h, b, defs)

def icon(background, body, defs=''):
    return svg(300, 180, f'<rect width="300" height="180" fill="{background}"/>{body}', defs)
def icon_flight():
    return icon('#d93a63', '<circle cx="240" cy="46" r="24" fill="#ffd166"/><g fill="#ffffff" fill-opacity="0.45"><ellipse cx="62" cy="132" rx="48" ry="11"/><ellipse cx="236" cy="118" rx="42" ry="10"/></g>' + balloon(150, 80, 1.35, ('#ffffff', '#ffd166', '#118ab2')))
def icon_music():
    notes = ''.join(f'<g transform="translate({x} {y}) scale({s})" fill="{c}"><ellipse cx="0" cy="40" rx="13" ry="10" transform="rotate(-18 0 40)"/><ellipse cx="50" cy="32" rx="13" ry="10" transform="rotate(-18 50 32)"/><path d="M8,40 L8,-22 L62,-32 L62,32 L56,32 L56,-14 L14,-6 L14,40 Z"/></g>'
                    for x, y, s, c in ((112, 84, 1.45, '#ffffff'), (34, 60, .7, '#073b4c'), (232, 118, .7, '#ffd166')))
    return icon('#05876a', notes)
def icon_food():
    b = '<path d="M112,62 L188,62 L150,162 Z" fill="#d98a3d"/><path d="M124,66 L160,136 M146,64 L170,110 M176,66 L140,136 M154,64 L130,110" stroke="#a8622a" stroke-width="3"/>'
    b += '<circle cx="128" cy="50" r="25" fill="#ff8fab"/><circle cx="172" cy="50" r="25" fill="#fff3d6"/><circle cx="150" cy="30" r="25" fill="#a0e8af"/><circle cx="162" cy="10" r="8" fill="#d00000"/>'
    b += ''.join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#ffffff" fill-opacity="0.55"/>' for x, y, r in ((40, 40, 9), (64, 120, 6), (250, 60, 7), (232, 140, 10), (30, 150, 5), (270, 112, 4)))
    return icon('#db640a', b)

# ------------------------------------------------------------------- OOXML

NS = ('xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"')
HEAD = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/'
CT = 'application/vnd.openxmlformats-officedocument.wordprocessingml.'

def rich(s, rpr=''):
    """Text with *italic*, **bold**, ^{super}, _{sub} and [[raw XML]]."""
    import re
    out, bold, italic = '', False, False
    for token in re.split(r'(\*\*|\*|\^\{[^}]*\}|_\{[^}]*\}|\[\[.*?\]\]|\t)', s):
        if token == '**': bold = not bold; continue
        if token == '*': italic = not italic; continue
        if not token: continue
        if token.startswith('[['): out += token[2:-2]; continue
        pr = ('<w:b/>' if bold and '<w:b/>' not in rpr else '') + ('<w:i/>' if italic else '') + rpr
        if token == '\t': out += f'<w:r><w:rPr>{pr}</w:rPr><w:tab/></w:r>' if pr else '<w:r><w:tab/></w:r>'; continue
        if token.startswith(('^{', '_{')):
            pr += f'<w:vertAlign w:val="{"superscript" if token[0] == "^" else "subscript"}"/>'
            token = token[2:-1]
        # Greek in Times New Roman: the free fonts for Calibri and Cambria that
        # wxoffice measures do not have all of these letters
        for part in re.split('([δρτ∂]+)', token):
            if not part: continue
            r = font('Times New Roman') + re.sub('<w:rFonts[^>]*/>', '', pr) if part[0] in 'δρτ∂' else pr
            r = re.sub('^((?:<w:[bi]/>)+)(<w:rFonts[^>]*/>)', r'\2\1', r)
            out += f'<w:r>{"<w:rPr>" + r + "</w:rPr>" if r else ""}<w:t xml:space="preserve">{escape(part)}</w:t></w:r>'
    return out

def p(content='', style='', ppr='', rpr='', raw=False):
    pr = (f'<w:pStyle w:val="{style}"/>' if style else '') + ppr
    return f'<w:p>{"<w:pPr>" + pr + "</w:pPr>" if pr else ""}{content if raw else rich(content, rpr)}</w:p>'

def field(name, rpr=''):
    pr = f'<w:rPr>{rpr}</w:rPr>' if rpr else ''
    return (f'<w:r>{pr}<w:fldChar w:fldCharType="begin"/></w:r><w:r>{pr}<w:instrText xml:space="preserve"> {name} </w:instrText></w:r>'
            f'<w:r>{pr}<w:fldChar w:fldCharType="separate"/></w:r><w:r>{pr}<w:t>1</w:t></w:r><w:r>{pr}<w:fldChar w:fldCharType="end"/></w:r>')

class Doc:
    def __init__(self, pictures): self.pictures, self.media, self.notes = pictures, [], []

    def picture(self, name, width_twips, alt):
        data = self.pictures[name]
        w, h = struct.unpack('>II', data[16:24])
        cx = width_twips * 635
        cy = cx * h // w
        self.media.append(name)
        n = len(self.media)
        # 1 pt, so that no space for descenders is left below the picture
        return (f'<w:r><w:rPr><w:sz w:val="2"/></w:rPr><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="{cx}" cy="{cy}"/>'
                f'<wp:docPr id="{n}" name="{name}" descr="{escape(alt)}"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
                f'<pic:pic><pic:nvPicPr><pic:cNvPr id="{n}" name="{name}.png"/><pic:cNvPicPr/></pic:nvPicPr>'
                f'<pic:blipFill><a:blip r:embed="img{n}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
                f'<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="{cx}" cy="{cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
                f'</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>')

    def note(self, s):
        self.notes.append(s)
        return f'[[<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr><w:footnoteReference w:id="{len(self.notes)}"/></w:r>]]'

    def save(self, path, title, body, styles, header='', footer='', settings=''):
        parts, rels, types = {}, [('rStyles', 'styles', 'styles.xml'), ('rSettings', 'settings', 'settings.xml')], ''
        for n, name in enumerate(self.media, 1):
            parts[f'word/media/image{n}.png'] = self.pictures[name]
            rels.append((f'img{n}', 'image', f'media/image{n}.png'))
        for kind, content, tag in (('header', header, 'hdr'), ('footer', footer, 'ftr')):
            if content:
                parts[f'word/{kind}1.xml'] = f'{HEAD}<w:{tag} {NS}>{content}</w:{tag}>'
                rels.append((f'r{kind}', kind, f'{kind}1.xml'))
                types += f'<Override PartName="/word/{kind}1.xml" ContentType="{CT}{kind}+xml"/>'
        note_settings = ''
        if self.notes:
            sep = lambda i, t, e: f'<w:footnote w:type="{t}" w:id="{i}"><w:p><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:{e}/></w:r></w:p></w:footnote>'
            xml = sep(-1, 'separator', 'separator') + sep(0, 'continuationSeparator', 'continuationSeparator')
            for i, s in enumerate(self.notes, 1):
                xml += f'<w:footnote w:id="{i}">' + p('[[<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr><w:footnoteRef/></w:r>]] ' + s, 'FootnoteText') + '</w:footnote>'
            parts['word/footnotes.xml'] = f'{HEAD}<w:footnotes {NS}>{xml}</w:footnotes>'
            rels.append(('rNotes', 'footnotes', 'footnotes.xml'))
            types += f'<Override PartName="/word/footnotes.xml" ContentType="{CT}footnotes+xml"/>'
            note_settings = '<w:footnotePr><w:footnote w:id="-1"/><w:footnote w:id="0"/></w:footnotePr>'
        word = 'http://schemas.microsoft.com/office/word'
        parts['word/settings.xml'] = (f'{HEAD}<w:settings {NS}>{settings}<w:characterSpacingControl w:val="doNotCompress"/>{note_settings}<w:compat>' +
            ''.join(f'<w:compatSetting w:name="{n}" w:uri="{word}" w:val="{v}"/>' for n, v in (('compatibilityMode', 15), ('overrideTableStyleFontSizeAndJustification', 1), ('enableOpenTypeFeatures', 1), ('doNotFlipMirrorIndents', 1))) +
            '</w:compat></w:settings>')
        parts['word/styles.xml'] = f'{HEAD}<w:styles {NS}>{styles}</w:styles>'
        parts['word/document.xml'] = f'{HEAD}<w:document {NS}><w:body>{body}</w:body></w:document>'
        parts['word/_rels/document.xml.rels'] = f'{HEAD}<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' + ''.join(f'<Relationship Id="{i}" Type="{REL}{t}" Target="{f}"/>' for i, t, f in rels) + '</Relationships>'
        parts['docProps/core.xml'] = f'{HEAD}<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>{escape(title)}</dc:title></cp:coreProperties>'
        parts['_rels/.rels'] = (f'{HEAD}<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="{REL}officeDocument" Target="word/document.xml"/>'
            '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>')
        first = (f'{HEAD}<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            f'<Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Override PartName="/word/document.xml" ContentType="{CT}document.main+xml"/>'
            f'<Override PartName="/word/styles.xml" ContentType="{CT}styles+xml"/><Override PartName="/word/settings.xml" ContentType="{CT}settings+xml"/>'
            f'<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>{types}</Types>')
        with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
            for name, data in [('[Content_Types].xml', first), *parts.items()]:
                info = zipfile.ZipInfo(name, (2026, 12, 24, 12, 0, 0))  # the same bytes every time
                info.compress_type = zipfile.ZIP_DEFLATED
                z.writestr(info, data)

def font(name): return f'<w:rFonts w:ascii="{name}" w:hAnsi="{name}" w:cs="{name}"/>'
def size(points): return f'<w:sz w:val="{round(points*2)}"/><w:szCs w:val="{round(points*2)}"/>'
def colour(c): return f'<w:color w:val="{c}"/>'
def space(before=0, after=0, line=240): return f'<w:spacing w:before="{before}" w:after="{after}" w:line="{line}" w:lineRule="auto"/>'
def jc(v): return f'<w:jc w:val="{v}"/>'
def style(id, name, ppr='', rpr='', based='Normal', nxt='', kind='paragraph'):
    default = ' w:default="1"' if id in ('Normal', 'DefaultParagraphFont', 'TableNormal') else ''
    return (f'<w:style w:type="{kind}"{default} w:styleId="{id}"><w:name w:val="{name}"/>' + (f'<w:basedOn w:val="{based}"/>' if based and not default else '') +
            (f'<w:next w:val="{nxt}"/>' if nxt else '') + '<w:qFormat/>' + (f'<w:pPr>{ppr}</w:pPr>' if ppr else '') + (f'<w:rPr>{rpr}</w:rPr>' if rpr else '') + '</w:style>')
def base_styles(rpr, ppr):
    return (f'<w:docDefaults><w:rPrDefault><w:rPr>{rpr}<w:lang w:val="en-GB"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr>{ppr}</w:pPr></w:pPrDefault></w:docDefaults>' +
            style('Normal', 'Normal') + '<w:style w:type="character" w:default="1" w:styleId="DefaultParagraphFont"><w:name w:val="Default Paragraph Font"/></w:style>'
            '<w:style w:type="table" w:default="1" w:styleId="TableNormal"><w:name w:val="Normal Table"/><w:tblPr><w:tblInd w:w="0" w:type="dxa"/><w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/><w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>')

def cell(content, width, fill='', borders='', margins='', valign='', span=0):
    return (f'<w:tc><w:tcPr><w:tcW w:w="{width}" w:type="dxa"/>' + (f'<w:gridSpan w:val="{span}"/>' if span else '') + (f'<w:tcBorders>{borders}</w:tcBorders>' if borders else '') +
            (f'<w:shd w:val="clear" w:color="auto" w:fill="{fill}"/>' if fill else '') + (f'<w:tcMar>{margins}</w:tcMar>' if margins else '') +
            (f'<w:vAlign w:val="{valign}"/>' if valign else '') + f'</w:tcPr>{content}</w:tc>')
def row(cells, height=0, header=False):
    pr = '<w:cantSplit/>' + (f'<w:trHeight w:val="{height}" w:hRule="atLeast"/>' if height else '') + ('<w:tblHeader/>' if header else '')
    return f'<w:tr><w:trPr>{pr}</w:trPr>{"".join(cells)}</w:tr>'
def table(rows, widths, borders='', align=''):
    return (f'<w:tbl><w:tblPr><w:tblW w:w="{sum(widths)}" w:type="dxa"/>' + (jc(align) if align else '') + (f'<w:tblBorders>{borders}</w:tblBorders>' if borders else '') +
            f'<w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>{"".join(f"<w:gridCol w:w={chr(34)}{w}{chr(34)}/>" for w in widths)}</w:tblGrid>{"".join(rows)}</w:tbl>')
def border(side, sz, c): return f'<w:{side} w:val="single" w:sz="{sz}" w:space="0" w:color="{c}"/>'
def margins(top, left, bottom, right): return ''.join(f'<w:{s} w:w="{v}" w:type="dxa"/>' for s, v in (('top', top), ('left', left), ('bottom', bottom), ('right', right)))

# ------------------------------------------------------------------- paper

def lake_study(pictures):
    d = Doc(pictures)
    BLUE, W, COL = '1F3864', 9638, 4592
    styles = base_styles(font('Cambria') + size(10), space(0, 0, 252))
    styles += style('Title', 'Title', space(0, 120, 240) + jc('center'), font('Cambria') + '<w:b/>' + colour(BLUE) + size(21))
    styles += style('Heading1', 'heading 1', '<w:keepNext/><w:keepLines/>' + space(200, 80, 240) + '<w:outlineLvl w:val="0"/>', font('Calibri') + '<w:b/>' + colour(BLUE) + size(12.5), nxt='BodyText')
    styles += style('BodyText', 'Body Text', space(0, 80, 252) + jc('both'))
    styles += style('Caption', 'caption', space(60, 160, 240), font('Calibri') + size(8.5))
    styles += style('Bibliography', 'Bibliography', space(0, 50, 240) + '<w:ind w:left="300" w:hanging="300"/>', size(9))
    styles += style('Header', 'header', '<w:tabs><w:tab w:val="right" w:pos="9638"/></w:tabs>', font('Calibri') + size(8.5) + '')
    styles += style('Footer', 'footer', '<w:tabs><w:tab w:val="right" w:pos="9638"/></w:tabs>', font('Calibri') + size(8.5))
    styles += style('FootnoteText', 'footnote text', space(0, 20, 240), size(8))
    styles += style('FootnoteReference', 'footnote reference', '', '<w:vertAlign w:val="superscript"/>', 'DefaultParagraphFont', kind='character')

    first = {'n': True}
    def section(columns, last=False):
        refs = '<w:headerReference w:type="default" r:id="rheader"/><w:footerReference w:type="default" r:id="rfooter"/>' if first['n'] else ''
        first['n'] = False
        s = (f'<w:sectPr>{refs}<w:type w:val="continuous"/><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1361" w:right="1134" w:bottom="1247" w:left="1134" w:header="680" w:footer="624" w:gutter="0"/>'
             f'<w:cols w:num="{columns}" w:space="454"/></w:sectPr>')
        return s
    def ending(paragraph, columns):  # the section ends with this paragraph
        s = section(columns)
        return paragraph.replace('</w:pPr>', s + '</w:pPr>', 1)

    months = {t: (surface(t), temperature(10, t), *stability(t)) for t in MONTHS}
    peak = max(months, key=lambda t: months[t][2])
    f2 = lambda v: f'{v:.1f}'

    b = p('Seasonal Stratification of a Small Alpine Lake:[[<w:r><w:br/></w:r>]]A Minimal Model' + d.note('Sample document of WxOffice. Authors, institutes and Lake Ember are invented; all values are results of the model described here, not measurements.'), 'Title')
    b += p('E. Marlow^{1}, T. Okafor^{2} and L. Brandt^{1}',
           ppr=space(0, 40) + jc('center'), rpr=font('Calibri') + size(11.5))
    b += p('^{1} Institute of Mountain Hydrology   ^{2} Department of Aquatic Physics', ppr=space(0, 180) + jc('center'), rpr=font('Calibri') + colour('595959') + size(9))
    abstract = (f'**Abstract.** Lakes of the temperate zone separate into a warm upper layer and a cold deep layer every summer. We describe this cycle for a lake of 25 m depth with '
                f'only seven parameters: the temperature of the deep water, the highest surface temperature, its date, the length of the season, and the thickness, first depth and sinking rate of the thermocline. The model reaches '
                f'{f2(months[8][0])} °C at the surface at the beginning of August, lets the thermocline sink by 1.1 m per month and places the greatest stability of the water column in {MONTHS[peak]}. '
                f'It is meant as a reference for teaching and for the first check of field data.')
    b += table([row([cell(p(abstract, ppr=space(0, 60, 252) + jc('both'), rpr=size(9.5)) +
                            p('**Keywords:** limnology, thermocline, buoyancy frequency, seasonal cycle', ppr=space(0, 0), rpr=font('Calibri') + colour(BLUE) + size(9)),
                            W, 'EAF1FA', border('left', 24, '257DE0'), margins(140, 220, 140, 220))])], [W])
    b += ending(p('', ppr=space(0, 0, 20)), 1)

    b += p('1  Introduction', 'Heading1')
    b += p('Water is densest near 4 °C. This simple fact shapes the life of a lake: in spring the whole water column mixes, in summer a light, warm layer floats on the cold deep water, and in autumn the '
           'wind mixes both again [1, 2]. The boundary between the layers, the *thermocline*, limits the exchange of oxygen and nutrients' +
           d.note('Oxygen used up by decay near the bottom is therefore replaced only after the autumn overturn.') + ' and so decides where fish and algae can live.', 'BodyText')
    b += p('Detailed models describe wind, radiation and inflow hour by hour. For many questions much less is enough. Here we ask how far seven parameters can go.', 'BodyText')
    b += p('2  Model', 'Heading1')
    b += p('The temperature *T* at depth *z* and time *t* (in months) follows a smooth step between the surface temperature *T*_{s} and the deep water temperature *T*_{d}:', 'BodyText')
    eq = lambda s, n: p(f'\t{s}\t({n})', 'BodyText', f'<w:tabs><w:tab w:val="center" w:pos="{COL//2}"/><w:tab w:val="right" w:pos="{COL}"/></w:tabs>' + space(40, 120) + jc('left'))
    b += eq('*T* = *T*_{d} + (*T*_{s} − *T*_{d}) / (1 + e^{(z − h)/δ})', 1)
    b += p(f'with the depth *h* of the thermocline and its thickness *δ* = {THICKNESS} m.' + d.note('The step is scaled so that it gives exactly *T*_{s} at the surface.') +
           f' The thermocline lies at 3 m at the beginning of April and sinks by 1.1 m per month. The surface temperature follows a bell curve,', 'BodyText')
    b += eq('*T*_{s} = *T*_{d} + (*T*_{max} − *T*_{d}) · e^{−((t − t₀)/τ)²}'.replace('₀', '0'), 2)
    b += p(f'with its maximum *T*_{{max}} = {T_MAX:.0f} °C at the time *t*_{{0}} around the first of August, the deep water at *T*_{{d}} = {T_DEEP} °C and the length of the season *τ* = {T_WIDTH} months.', 'BodyText')
    b += p('The stability of the layers is given by the buoyancy frequency *N*, with the density *ρ* of fresh water and the acceleration of gravity *g*:', 'BodyText')
    b += eq('*N*^{2} = (*g* / *ρ*) · ∂*ρ* / ∂*z*', 3)
    b += p('3  Results', 'Heading1')
    b += p(f'Figure 1 shows four profiles. In May the lake is still almost uniform. In August the upper four metres are warmer than {math.floor(temperature(4, 8)):.0f} °C, while the water below 15 m '
           f'stays colder than {math.ceil(temperature(15, 8)):.0f} °C. June and October have similar surface temperatures, but in October the warm layer reaches about four metres deeper.', 'BodyText')
    b += p(d.picture('profiles', COL, 'Line chart of the modelled water temperature against depth for May, June, August and October'), ppr='<w:keepNext/>' + space(80, 0), raw=True)
    b += p('**Figure 1.** Modelled temperature profiles of Lake Ember in four months.', 'Caption')
    b += p('Figure 2 follows the whole season. Heat enters from above and is carried down slowly, so that the water at 10 m is warmest only in September, weeks after the surface.', 'BodyText') if \
        max(range(40, 111), key=lambda k: temperature(10, k / 10)) >= 85 else ''
    b += ending(p(f'Table 1 lists the monthly values. The buoyancy frequency is highest in {MONTHS[peak]}, with *N*^{{2}} = {months[peak][2]*1000:.2f} · 10^{{−3}} s^{{−2}} at a depth of {months[peak][3]:.1f} m.', 'BodyText', space(0, 80, 252) + jc('both')), 2)

    b += p(d.picture('season', W, 'Heat map of the modelled water temperature by month and depth, with the thermocline as a dashed line'), ppr='<w:keepNext/>' + space(120, 0) + jc('center'), raw=True)
    b += ending(p('**Figure 2.** Modelled water temperature from April to November by depth. The dashed line is the depth *h* of the thermocline.', 'Caption', space(60, 160, 240)), 1)

    widths = [1192, 850, 850, 850, 850]
    top, mid, bottom = border('top', 12, BLUE), border('bottom', 6, BLUE), border('bottom', 12, BLUE)
    small = font('Calibri') + size(9)
    c = lambda s, i, fill='', bd='', bold='': cell(p(bold + s + bold, ppr=space(30, 30) + jc('left' if i == 0 else 'right'), rpr=small), widths[i], fill, bd, margins(0, 70, 0, 70), 'bottom')
    rows = [row([c(s, i, 'EAF1FA', top + mid, '**') for i, s in enumerate(('Month', '*T*_{s} (°C)', '*T*_{10} (°C)', '*h* (m)', '*N*^{2}_{max}'))], header=True)]
    for t, (ts, tb, n2, _) in months.items():
        last = t == 11
        rows.append(row([c(s, i, 'FFF1E6' if t == peak else '', bottom if last else '') for i, s in enumerate((MONTHS[t], f2(ts), f2(tb), f2(thermocline(t)), f'{n2*1000:.2f}'))]))
    b += p('**Table 1.** Surface temperature *T*_{s}, temperature at 10 m, depth of the thermocline *h* and highest stability *N*^{2} (10^{−3} s^{−2}). Shaded: the most stable month.', 'Caption', '<w:keepNext/>' + space(0, 80, 240))
    b += table(rows, widths)
    b += p(f'The stability changes far more than the temperature (Figure 3): from May to {MONTHS[peak]} it grows by a factor of {months[peak][2]/months[5][2]:.0f}, because the layers differ more and the density of warm water depends more strongly on temperature.', 'BodyText', space(200, 80, 252) + jc('both'))
    b += p(d.picture('stability', COL, 'Bar chart of the highest stability of the water column by month'), ppr='<w:keepNext/>' + space(80, 0), raw=True)
    b += p('**Figure 3.** Highest stability *N*^{2} of the modelled water column by month.', 'Caption')
    b += p('4  Discussion', 'Heading1', space(240, 80, 240))
    b += p('Seven parameters reproduce the main features of the seasonal cycle: the uniform spring, the sharp summer layers and the slow deepening in autumn. The model leaves out ' +
           'ice, wind and inflow.' + d.note('A thin ice cover would turn the layers around: 0 °C at the top, 4 °C at the bottom.') +
           ' It should therefore not be used for single storms or for the winter. For such cases indices from buoy data [3] or numerical models are the better choice; processes besides temperature are reviewed in [4].', 'BodyText')
    b += p('5  Conclusion', 'Heading1')
    b += p('A minimal model is no substitute for measurements, but it shows at a glance what to expect of them. A profile that differs much from Figure 1 deserves a second look, at the lake or at the thermometer.', 'BodyText')
    b += p('References', 'Heading1')
    for n, s in enumerate(('Wetzel, R. G. (2001). *Limnology: Lake and River Ecosystems*, 3rd ed. Academic Press.',
                           'Hutchinson, G. E. (1957). *A Treatise on Limnology*, Vol. 1. Wiley.',
                           'Read, J. S. et al. (2011). Derivation of lake mixing and stratification indices from high-resolution lake buoy data. *Environmental Modelling & Software* 26, 1325–1336.',
                           'Boehrer, B. & Schultze, M. (2008). Stratification of lakes. *Reviews of Geophysics* 46, RG2005.'), 1):
        item = p(f'{n}.\t{s}', 'Bibliography')
        b += ending(item, 2) if n == 4 else item
    # an empty section after the text, so that the columns above are balanced
    b += p('', ppr=space(0, 0, 20)) + section(1)
    grey = colour('595959')
    # a table for the line below: wxoffice does not draw the borders of paragraphs yet
    line = border('bottom', 8, '257DE0')
    header = table([row([cell(p(s, 'Header', space(0, 60) + jc(side), rpr=grey), W // 2, '', line, margins(0, 0, 0, 0))
                         for s, side in (('Marlow, Okafor & Brandt', 'left'), ('Seasonal Stratification of a Small Alpine Lake', 'right'))])], [W // 2] * 2) + p('', 'Header', space(0, 0, 20))
    footer = p(rich('WxOffice sample document\tPage ', grey) + field('PAGE', grey) + rich(' of ', grey) + field('NUMPAGES', grey), 'Footer', raw=True)
    d.save(os.path.join(HERE, 'lake_study.docx'), 'Seasonal Stratification of a Small Alpine Lake', b, styles, header, footer,
           '<w:autoHyphenation/><w:hyphenationZone w:val="284"/>')

# ---------------------------------------------------------------- brochure

def skyfest(pictures):
    d = Doc(pictures)
    W = 10206
    PURPLE, PINK, GREEN, ORANGE, YELLOW, NAVY = '3D348B', 'D93A63', '05876A', 'DB640A', 'FFD166', '073B4C'
    WHITE = colour('FFFFFF')
    styles = base_styles(font('Calibri') + colour('2B2B3A') + size(11), space(0, 80, 264))
    styles += style('Title', 'Title', space(0, 0, 216) + jc('center'), '<w:b/>' + WHITE + size(46))
    styles += style('Subtitle', 'Subtitle', space(0, 0) + jc('center'), colour(YELLOW) + size(17))
    styles += style('Heading1', 'heading 1', '<w:keepNext/>' + space(260, 100, 240) + '<w:outlineLvl w:val="0"/>', '<w:b/>' + colour(PURPLE) + size(23))
    styles += style('Heading2', 'heading 2', '<w:keepNext/>' + space(60, 40, 240) + '<w:outlineLvl w:val="1"/>', '<w:b/>' + WHITE + size(16))

    b = p(d.picture('hero', W, 'Hot-air balloons over the mountains at sunset'), ppr=space(0, 0) + jc('center') + '<w:rPr><w:sz w:val="2"/></w:rPr>', raw=True)
    b += table([row([cell(p('SkyFest 2027', 'Title') + p('The Hot-Air Balloon Festival in Lumina Valley', 'Subtitle') +
                          p('11 – 13 June 2027', ppr=space(100, 0) + jc('center'), rpr='<w:b/>' + WHITE + size(15)), W, PURPLE, '', margins(200, 200, 240, 200))])], [W], align='center')
    b += p('Look up. This is your weekend.', 'Heading1', jc('center'))
    b += p('Sixty balloons, three days, one valley full of colour: from the first launch at sunrise to the glowing night on the lake, SkyFest is a feast for all who like to look up. '
           '**Fly along, dance along, or simply lie in the grass and count the balloons.**', ppr=space(0, 200, 276) + jc('center'), rpr=size(12.5))
    third = W // 3
    gap = lambda *sides: ''.join(border(s, 48, 'FFFFFF') for s in sides)
    cards = (('flight', 'Fly', PINK, 'Rise over the valley with an experienced pilot. Forty minutes of silence, wind and wide views.', 'A white and yellow balloon'),
             ('music', 'Dance', GREEN, 'Twelve bands on two stages, from brass to electro. In the evening the balloons glow to the beat.', 'Music notes'),
             ('food', 'Taste', ORANGE, 'Pancakes for early birds, mountain cheese at noon, and the best ice cream between two peaks.', 'An ice cream cone'))
    sides = (('right',), ('left', 'right'), ('left',))
    b += table([row([cell(p(d.picture(n, third - 360, alt), ppr=space(0, 0) + jc('center'), raw=True) + p(h, 'Heading2', space(100, 40) + jc('center')) +
                          p(s, ppr=space(0, 0, 252) + jc('center'), rpr=WHITE + size(11.5)), third, c, gap(*sides[i]), margins(80, 180, 200, 180)) for i, (n, h, c, s, alt) in enumerate(cards)])],
               [third] * 3, align='center')

    b += p('', ppr=space(0, 0, 200))
    quarter = W // 4
    facts = (('60', 'balloons', PINK), ('3', 'days', ORANGE), ('12', 'bands', GREEN), ('1', 'blue sky', '2F6FDB'))
    b += table([row([cell(p(n, ppr=space(0, 0, 216) + jc('center'), rpr='<w:b/>' + colour(c) + size(28)) + p(s, ppr=space(0, 0) + jc('center'), rpr=size(13)),
                          quarter, 'F4F1FB', '', margins(70, 60, 90, 60)) for n, s, c in facts])], [quarter] * 4, align='center')

    b += p(d.picture('night', W, 'Glowing balloons at night, mirrored in the lake'), ppr='<w:pageBreakBefore/>' + space(0, 0) + jc('center'), raw=True)
    b += p('Three days in the sky', 'Heading1')
    widths = [1700, 2835, 2836, 2835]
    head = [row([cell(p(s, ppr=space(80, 80) + (jc('center') if i else ''), rpr='<w:b/>' + WHITE + size(12)), widths[i], c) for i, (s, c) in
                 enumerate((('', NAVY), ('Friday', PINK), ('Saturday', GREEN), ('Sunday', ORANGE)))], header=True)]
    days = (('Sunrise', '–', 'Mass launch of sixty balloons', 'Dawn flight and breakfast in the meadow'),
            ('Morning', 'Arrival, camping opens', 'Kite workshop for children', 'Balloon race to the old mill'),
            ('Afternoon', 'Opening parade', 'Street food market', 'Prize-giving and farewell concert'),
            ('Night', 'Welcome concert', '**Night glow on the lake**', '–'))
    tints = ('FDE4EA', 'DDF5EF', 'FEEBD6')
    lines = ''.join(border(s, 12, 'FFFFFF') for s in ('top', 'left', 'bottom', 'right', 'insideH', 'insideV'))
    for r in days:
        head.append(row([cell(p(('**' + s + '**') if i == 0 else s, ppr=space(80, 80) + (jc('center') if i else ''), rpr=(WHITE if i == 0 else '') + size(11)), widths[i],
                              NAVY if i == 0 else tints[i - 1], valign='center') for i, s in enumerate(r)], 600))
    b += table(head, widths, lines, 'center')
    b += p('Pick your ticket', 'Heading1')
    tickets = (('Day Ticket', '€ 19', 'One day, all stages, all launches', '2F6FDB'), ('Weekend Pass', '€ 45', 'Three days, camping included', '7B2CBF'), ('Sky Pass', '€ 189', 'Weekend Pass and one flight', 'D6336C'))
    b += table([row([cell(p(n, ppr=space(0, 0) + jc('center'), rpr='<w:b/>' + WHITE + size(14)) + p(price, ppr=space(0, 0, 228) + jc('center'), rpr='<w:b/>' + colour('FFE08A') + size(32)) +
                          p(s, ppr=space(20, 0) + jc('center'), rpr=WHITE + size(10.5)), third, c, gap(*sides[i]), margins(160, 160, 180, 160)) for i, (n, price, s, c) in enumerate(tickets)])], [third] * 3, align='center')
    b += p('Children under twelve come in free. Flights depend on the weather; if yours cannot start, you get your money back.', ppr=space(140, 160) + jc('center'), rpr='<w:i/>' + colour('595968') + size(10.5))
    half = W // 2
    tips = (('Getting here', 'Take the train to Lumina and the free shuttle bus to the lake. By bike it is a pretty ride of six kilometres along the river.', PINK),
            ('What to bring', 'Good shoes for the dewy morning meadow, a warm jacket for the night glow, sunglasses, and a camera with plenty of space.', GREEN))
    b += table([row([cell(p(h, ppr=space(0, 40), rpr='<w:b/>' + colour(c) + size(14)) + p(s, ppr=space(0, 0, 259)), half, '', border('left', 36, c), margins(40, 200, 40, 200)) for h, s, c in tips])], [half] * 2, align='center')
    b += p('', ppr=space(0, 0, 240))
    b += table([row([cell(p('Book now: www.skyfest.example', ppr=space(0, 20) + jc('center'), rpr='<w:b/>' + colour(PURPLE) + size(20)) +
                          p('Lumina Valley · 20 minutes by shuttle bus from Lumina station', ppr=space(0, 0) + jc('center'), rpr=colour(PURPLE) + size(11.5)), W, YELLOW, '', margins(180, 200, 180, 200))])], [W], align='center')
    b += p('', ppr=space(0, 0, 20), rpr='')
    b += '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="850" w:right="850" w:bottom="700" w:left="850" w:header="400" w:footer="400" w:gutter="0"/></w:sectPr>'
    d.save(os.path.join(HERE, 'skyfest.docx'), 'SkyFest 2027', b, styles)

if __name__ == '__main__':
    pictures = render({'profiles': (1380, chart_profiles()), 'stability': (1380, chart_stability()), 'season': (1860, chart_season()), 'hero': (1800, picture_hero()), 'night': (1800, picture_night()),
                       'flight': (900, icon_flight()), 'music': (900, icon_music()), 'food': (900, icon_food())})
    lake_study(pictures)
    skyfest(pictures)
    if len(sys.argv) > 1:  # keep the pictures, to look at them
        for name, data in pictures.items():
            open(os.path.join(sys.argv[1], name + '.png'), 'wb').write(data)
