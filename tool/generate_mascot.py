#!/usr/bin/env python3
"""Converts the approved Karamuk mockup (placement D7) into Dart art data.

    python tool/generate_mascot.py tool/mascot_source.html lib/presentation/mascot/mascot_art.dart

The input is tool/mascot_source.html: the defs block and the four cat SVGs
(idle, done, celebration, spooked) copied from the approved mockup
cat-placement-d7.html (docs/design is not in the repository). The idle bust is
the base; the other variants supply the tufts, the puffed tail, the mouths and
the raised paw. The script writes `lib/presentation/mascot/mascot_art.dart`. Run it again after the art changes;
never edit the generated file by hand.

Resolved on the way: inherited fill/stroke/opacity, element opacity (folded
into the leaves), transforms (flattened to 2x3 matrices), clip-path references
and ellipse/circle/rect shapes (kept as ovals or turned into paths).
"""
import math
import re
import sys
import xml.etree.ElementTree as ET

SRC = sys.argv[1]
OUT = sys.argv[2]
html = open(SRC, encoding='utf-8').read()


def local(tag):
    return tag.split('}')[-1]


def svg_of(uid):
    match = re.search(r'<svg class="cat bust" id="cat-%s".*?</svg>' % uid, html, re.S)
    return ET.fromstring(match.group(0))


# --------------------------------------------------------------- definitions
defs_match = re.search(r'<svg width="0" height="0" style="position:absolute">\s*<defs>(.*?)</defs></svg>', html, re.S)
defs_root = ET.fromstring('<defs>' + defs_match.group(1) + '</defs>')
global_clips = {}
gradients = {}
for element in defs_root:
    tag = local(element.tag)
    if tag == 'clipPath':
        global_clips[element.attrib['id']] = element[0].attrib['d']
    elif tag in ('linearGradient', 'radialGradient'):
        gradients[element.attrib['id']] = element


def color(value):
    value = value.strip()
    if value.startswith('#'):
        h = value[1:]
        if len(h) == 3:
            h = ''.join(c * 2 for c in h)
        return int(h, 16)
    raise ValueError(value)


def num(x):
    x = float(x)
    text = ('%.4f' % x).rstrip('0').rstrip('.')
    if text in ('-0', ''):
        text = '0'
    return text if ('.' in text) else text + '.0'


def dart_str(text):
    return "'" + text.replace('\\', '\\\\').replace("'", "\\'") + "'"


def gradient_source(gid, element):
    radial = local(element.tag) == 'radialGradient'
    units = element.attrib.get('gradientUnits', 'objectBoundingBox')
    stops = []
    for stop in element:
        argb = (round(float(stop.attrib.get('stop-opacity', '1')) * 255) << 24) | color(stop.attrib['stop-color'])
        stops.append('(%s, 0x%08X)' % (num(stop.attrib['offset']), argb))
    stop_text = '[' + ', '.join(stops) + ']'
    obb = 'true' if units == 'objectBoundingBox' else 'false'
    if radial:
        a = element.attrib
        cx, cy, r = a['cx'], a['cy'], a['r']
        fx, fy = a.get('fx', cx), a.get('fy', cy)
        return ('ArtGradient.radial(%s, objectBoundingBox: %s, cx: %s, cy: %s, r: %s, fx: %s, fy: %s, stops: %s)'
                % (dart_str(gid), obb, num(cx), num(cy), num(r), num(fx), num(fy), stop_text))
    a = element.attrib
    return ('ArtGradient.linear(%s, objectBoundingBox: %s, x1: %s, y1: %s, x2: %s, y2: %s, stops: %s)'
            % (dart_str(gid), obb, num(a['x1']), num(a['y1']), num(a['x2']), num(a['y2']), stop_text))


# ---------------------------------------------------------------- transforms
def mat_mul(a, b):
    return [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1],
            a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
            a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]]


def parse_transform(text):
    result = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
    for name, args in re.findall(r'(\w+)\(([^)]*)\)', text or ''):
        v = [float(x) for x in re.split(r'[\s,]+', args.strip()) if x]
        if name == 'translate':
            m = [1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0]
        elif name == 'scale':
            m = [v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0]
        elif name == 'rotate':
            r = math.radians(v[0])
            c, s = math.cos(r), math.sin(r)
            m = [c, s, -s, c, 0, 0]
            if len(v) == 3:
                cx, cy = v[1], v[2]
                m = mat_mul(mat_mul([1, 0, 0, 1, cx, cy], m), [1, 0, 0, 1, -cx, -cy])
        else:
            raise ValueError(name)
        result = mat_mul(result, m)
    return result


def is_identity(m):
    return all(abs(a - b) < 1e-9 for a, b in zip(m, [1, 0, 0, 1, 0, 0]))


def matrix_source(m):
    return '[' + ', '.join(num(x) for x in m) + ']'


# ---------------------------------------------------------------- conversion
INHERITED = ('fill', 'stroke', 'stroke-width', 'stroke-linecap', 'stroke-linejoin')


def paint_source(value):
    if value is None or value == 'none':
        return None
    gradient = re.match(r'url\(#([^)]+)\)', value)
    if gradient:
        return ('grad', gradient.group(1))
    return ('color', color(value))


def shape_source(element, style, clips, opacity):
    tag = local(element.tag)
    a = element.attrib
    style = dict(style)
    for key in INHERITED:
        if key in a:
            style[key] = a[key]
    args = []
    if tag == 'path':
        head = 'ArtShape.path(%s' % dart_str(a['d'])
    elif tag == 'ellipse':
        head = 'ArtShape.oval(%s, %s, %s, %s' % (num(a.get('cx', 0)), num(a.get('cy', 0)), num(a['rx']), num(a['ry']))
    elif tag == 'circle':
        head = 'ArtShape.oval(%s, %s, %s, %s' % (num(a['cx']), num(a['cy']), num(a['r']), num(a['r']))
    elif tag == 'rect':
        x, y, w, h = (float(a[k]) for k in ('x', 'y', 'width', 'height'))
        d = 'M%s %sH%sV%sH%sZ' % (num(x), num(y), num(x + w), num(y + h), num(x))
        head = 'ArtShape.path(%s' % dart_str(d)
    else:
        raise ValueError(tag)
    fill = paint_source(style.get('fill', '#000000'))
    stroke = paint_source(style.get('stroke'))
    if fill:
        args.append('fill: 0x%08X' % (0xFF000000 | fill[1]) if fill[0] == 'color' else 'fillGradient: %s' % dart_str(fill[1]))
    if stroke:
        args.append('stroke: 0x%08X' % (0xFF000000 | stroke[1]) if stroke[0] == 'color' else 'strokeGradient: %s' % dart_str(stroke[1]))
        args.append('strokeWidth: %s' % num(style.get('stroke-width', '1')))
        cap = {'butt': 0, 'round': 1, 'square': 2}[style.get('stroke-linecap', 'butt')]
        join = {'miter': 0, 'round': 1, 'bevel': 2}[style.get('stroke-linejoin', 'miter')]
        if cap:
            args.append('cap: %d' % cap)
        if join:
            args.append('join: %d' % join)
    op = opacity * float(a.get('opacity', '1'))
    if abs(op - 1) > 1e-6:
        args.append('opacity: %s' % num(op))
    transform = parse_transform(a.get('transform'))
    if not is_identity(transform):
        args.append('transform: %s' % matrix_source(transform))
    return head + (', ' + ', '.join(args) if args else '') + ')'


def convert(element, style, clips, opacity=1.0):
    """Returns the Dart source of `element` as a list of ArtNode expressions."""
    tag = local(element.tag)
    if tag in ('defs', 'clipPath'):
        return []
    if tag != 'g':
        return [shape_source(element, style, clips, opacity)]
    a = element.attrib
    inner = dict(style)
    for key in INHERITED:
        if key in a:
            inner[key] = a[key]
    opacity *= float(a.get('opacity', '1'))
    local_clips = dict(clips)
    for child in element:
        if local(child.tag) == 'defs':
            for clip in child:
                local_clips[clip.attrib['id']] = clip[0].attrib['d']
    children = []
    for child in element:
        children += convert(child, inner, local_clips, opacity)
    transform = parse_transform(a.get('transform'))
    clip = None
    if 'clip-path' in a:
        clip = local_clips[re.match(r'url\(#([^)]+)\)', a['clip-path']).group(1)]
    if is_identity(transform) and clip is None:
        return children
    args = ['children: [' + ', '.join(children) + ']']
    if not is_identity(transform):
        args.append('transform: %s' % matrix_source(transform))
    if clip:
        args.append('clip: %s' % dart_str(clip))
    return ['ArtGroup(' + ', '.join(args) + ')']


def children_of(element):
    clips = dict(global_clips)
    for child in element:
        if local(child.tag) == 'defs':
            for clip in child:
                clips[clip.attrib['id']] = clip[0].attrib['d']
    out = []
    for child in element:
        out += convert(child, {}, clips)
    return out


def find(root, prefix):
    for e in root.iter():
        if e.attrib.get('id', '').startswith(prefix):
            return e
    raise KeyError(prefix)


idle, done, party, spooked = (svg_of(u) for u in ('aidle', 'adone', 'aparty', 'aspooked'))
emitted = []


def emit(name, doc, nodes):
    emitted.append('/// %s\nconst List<ArtNode> %s = [\n  %s,\n];\n' % (doc, name, ',\n  '.join(nodes)))


# --- tail: idle tail morphs into the puffed one slice by slice
def leaves(element, style, opacity=1.0):
    """Flat leaf shape sources of a subtree (groups only pass style on)."""
    out = []
    a = element.attrib
    inner = dict(style)
    for key in INHERITED:
        if key in a:
            inner[key] = a[key]
    opacity *= float(a.get('opacity', '1'))
    if local(element.tag) == 'g':
        for child in element:
            out += leaves(child, inner, opacity)
    elif local(element.tag) in ('path', 'circle', 'ellipse', 'rect'):
        out.append(shape_source(element, inner, {}, opacity))
    return out


tail_idle = find(idle, 'tail-aidle')
tail_spooked = find(spooked, 'tail-aspooked')
spooked_children = list(tail_spooked)
idle_leaves = []
for child in tail_idle:
    idle_leaves += leaves(child, {})
spooked_tufts = []
spooked_leaves = []
for child in spooked_children:
    if local(child.tag) == 'path' and child.attrib.get('fill') in ('#0B0F14', '#6F757C', '#FBF6EA') and 'stroke' not in child.attrib:
        spooked_tufts.append(child)
    else:
        spooked_leaves += leaves(child, {})
assert len(idle_leaves) == len(spooked_leaves), (len(idle_leaves), len(spooked_leaves))
pairs = ['ArtMorph(%s, %s)' % (a, b) for a, b in zip(idle_leaves, spooked_leaves)]
emitted.append('/// The tail, idle (puff 0) morphing into the puffed one (puff 1), slice by slice.\n'
               'const List<ArtMorph> mascotTail = [\n  %s,\n];\n' % ',\n  '.join(pairs))
tuft_lines = []
for child in spooked_tufts:
    fill = color(child.attrib['fill'])
    tuft_lines.append('ArtTuft(%s, 0x%08X)' % (dart_str(child.attrib['d']), 0xFF000000 | fill))
emitted.append('/// Bottle-brush tufts of the puffed tail (grow from the tail edge with the puff).\n'
               'const List<ArtTuft> mascotTailTufts = [\n  %s,\n];\n' % ',\n  '.join(tuft_lines))

# --- body
body = find(idle, 'body-aidle')
emit('mascotBody', 'Chest and body (idle).', children_of(body))
emit('mascotBodyTufts', 'Body tufts of the spooked pose.', children_of(find(spooked, 'body-tufts')))

# --- ears
for side in ('left', 'right'):
    name = side.capitalize()
    emit('mascotEar' + name, 'The %s ear.' % side, children_of(find(idle, 'ear-%s-aidle' % side)))
    emit('mascotEar%sTufts' % name, 'Tufts of the %s ear (spooked).' % side, children_of(find(spooked, 'ear-tufts-%s' % side)))

# --- face
face = find(idle, 'face-aidle')
cheek = find(face, 'cheek-tufts')
emit('mascotCheekTufts', 'Always-on cheek tufts.', children_of(cheek))
rest = [c for c in face if c is not cheek]
face_nodes = []
for child in rest:
    face_nodes += convert(child, {}, dict(global_clips))
emit('mascotFace', 'Head fill, rim light and highlights (clipped to the head).', face_nodes)
emit('mascotFurTufts', 'Spiky fur tufts around the head (spooked).', children_of(find(spooked, 'fur-tufts')))
emit('mascotMuzzle', 'White blaze, muzzle and whisker dots.', children_of(find(idle, 'muzzle-aidle')))
emit('mascotNose', 'Nose.', children_of(find(idle, 'nose-aidle')))
emit('mascotMouthClosed', 'Closed mouth (idle, curious).', children_of(find(idle, 'mouth-aidle')))
emit('mascotMouthOpen', 'Open mouth (done).', children_of(find(done, 'mouth-adone')))
emit('mascotMouthOpenBig', 'Wide open mouth (celebration).', children_of(find(party, 'mouth-aparty')))
emit('mascotMouthTiny', 'Small o (spooked).', children_of(find(spooked, 'mouth-aspooked')))

# --- whiskers: (polygon path, origin x, origin y) per whisker; group pivots
whisk_style = {'fill': find(idle, 'whiskers-aidle').attrib['fill']}
whisk_opacity = float(find(idle, 'whiskers-aidle').attrib['opacity'])
for side in ('left', 'right'):
    group = find(idle, 'whiskers-%s-aidle' % side)
    pivot = re.search(r'rotate\(([-\d.]+) ([-\d.]+) ([-\d.]+)\)', group.attrib['transform'])
    items = []
    for path in group:
        m = re.search(r'rotate\(([-\d.]+) ([-\d.]+) ([-\d.]+)\)', path.attrib['transform'])
        items.append('ArtWhisker(%s, %s, %s)' % (dart_str(path.attrib['d']), num(m.group(2)), num(m.group(3))))
    emitted.append('/// Whiskers of the %s side; pivot of the whole group is (%s, %s).\n'
                   'const List<ArtWhisker> mascotWhiskers%s = [\n  %s,\n];\n'
                   % (side, pivot.group(2), pivot.group(3), side.capitalize(), ',\n  '.join(items)))
emitted.append('/// Whisker fill (colour, opacity).\nconst int mascotWhiskerColor = 0x%08X;\nconst double mascotWhiskerOpacity = %s;\n'
               % (0xFF000000 | color(whisk_style['fill']), num(whisk_opacity)))

# --- paws
emit('mascotPawLeft', 'Resting left paw.', children_of(find(idle, 'paw-left-aidle')))
emit('mascotPawRight', 'Resting right paw.', children_of(find(idle, 'paw-right-aidle')))
emit('mascotPawRaised', 'Raised right paw with arm and toe beans (celebration).', children_of(find(party, 'paw-right-aparty')))

gradient_lines = [gradient_source(gid, el) for gid, el in gradients.items()]
header = '''// GENERATED by tool/generate_mascot.py from tool/mascot_source.html.
// Do not edit by hand: change the mockup (or the script) and regenerate.
// ignore_for_file: lines_longer_than_80_chars

import 'mascot_art_types.dart';

/// The 20 gradients of the mascot art (flat colour stops, no blur or filter).
const List<ArtGradient> mascotGradients = [
  %s,
];

''' % ',\n  '.join(gradient_lines)
open(OUT, 'w', encoding='utf-8', newline='\n').write(header + '\n'.join(emitted))
print('wrote', OUT, 'gradients', len(gradient_lines), 'tail pairs', len(pairs), 'tufts', len(tuft_lines))
