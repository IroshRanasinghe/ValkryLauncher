"""Prepares a new built-in car from one side photo.

    python3 tool/new_car.py toyota_vitz_2010 ~/Downloads/vitz.png
    python3 tool/new_car.py toyota_vitz_2010

The photo: the car's side, its background already removed (PNG or WebP with
see-through background), front to the right. Add --flip when the front is on
the left. Any colour works: it is turned grey.

The first way makes, from the photo:
  assets/cars/<id>/grey.webp        the car in grey, 1200 px wide
  tool/cars/<id>.json               its wheels (guessed) and the parts that
                                    are not paint (none yet)
and then does what the second way does.

The second way (no photo) only reads tool/cars/<id>.json again, and makes:
  assets/cars/<id>/paint_mask.webp  white where the car is painted
  build/new_car/<id>.png            a preview to check: the mask in red with
                                    the wheels and parts outlined over a grid,
                                    then the car in red and white as the
                                    launcher paints it
and prints what to add to lib/services/car_list.dart and pubspec.yaml.

Look at the preview, fix the wheels and add the parts that are not paint
(windows, lamps, grille, mirrors, trim) to the json as pixel outlines, and run
the second way again until the preview looks right.

Needs only Pillow (python3 -m pip install pillow).
"""
import json, os, re, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
WIDTH = 1200
AQUA = os.path.join(ROOT, 'assets/cars/aqua_photo/grey.webp')
TYRE = 1.32  # tyre radius / rim radius, as MovingPhoto.tyre


def stop(message):
    sys.stderr.write(message + '\n')
    sys.exit(1)


def luma(r, g, b):
    return (r * 299 + g * 587 + b * 114) // 1000


def opaque_median(image):
    """Middle brightness of the car's own pixels."""
    seen = sorted(
        luma(r, g, b) for r, g, b, a in image.getdata() if a > 200
    )
    return seen[len(seen) // 2]


def make_grey(photo, flip):
    image = Image.open(photo).convert('RGBA')
    if image.getchannel('A').getextrema()[0] == 255:
        stop('The photo has a background. Remove it first (any background '
             'remover gives a PNG with a see-through background).')
    if flip:
        image = image.transpose(Image.FLIP_LEFT_RIGHT)
    box = image.getchannel('A').point(lambda a: 255 if a > 128 else 0).getbbox()
    image = image.crop(box)
    height = round(image.height * WIDTH / image.width)
    image = image.resize((WIDTH, height), Image.LANCZOS)
    grey = Image.new('RGBA', image.size)
    grey.putdata([(l, l, l, a) for r, g, b, a in image.getdata()
                  for l in [luma(r, g, b)]])
    # As bright as the Aqua's photo, which the paints were made for.
    want = opaque_median(Image.open(AQUA).convert('RGBA'))
    have = max(1, opaque_median(grey))
    import math
    gamma = math.log(want / 255) / math.log(have / 255) if 0 < have < 255 else 1
    table = [round(255 * (v / 255) ** gamma) for v in range(256)]
    r, g, b, a = grey.split()
    l = r.point(table)
    return Image.merge('RGBA', (l, l, l, a))


def guess_wheels(grey):
    """The two tyres: where the car reaches lower than its sill. From how wide
    and deep each bump is, the circle it is part of."""
    w, h = grey.size
    px = grey.load()
    # Lowest solid pixel of each column; a soft ground shadow doesn't count.
    low = [max((y for y in range(h) if px[x, y][3] > 230), default=-1)
           for x in range(w)]
    middle = sorted(low[int(w * 0.35):int(w * 0.65)])
    sill = middle[len(middle) // 2]
    wheels = []
    for lo, hi in [(0, w // 2), (w // 2, w)]:
        cols = [x for x in range(lo, hi) if low[x] > sill + 3]
        if not cols:
            stop('Found no wheels: are both tyres in the photo, touching its '
                 'bottom edge?')
        # The widest run of columns, so a low bumper isn't taken for a tyre.
        runs, start = [], cols[0]
        for a, b in zip(cols, cols[1:] + [None]):
            if b != a + 1:
                runs.append((start, a))
                start = b
        x1, x2 = max(runs, key=lambda r: r[1] - r[0])
        bottom = max(low[x1:x2 + 1])
        lowest = [x for x in range(x1, x2 + 1) if low[x] >= bottom - 1]
        cx = sum(lowest) / len(lowest)
        half = (x2 - x1) / 2  # half the chord where the tyre meets the sill
        deep = bottom - sill
        tyre = (half * half + deep * deep) / (2 * deep)
        wheels.append([round(cx), round(bottom - tyre), round(tyre / TYRE)])
    return wheels


def make_mask(grey, wheels, parts):
    w, h = grey.size
    # Solid parts only: a soft ground shadow isn't paint.
    mask = grey.getchannel('A').point(lambda a: 255 if a > 230 else 0)
    holes = Image.new('L', (w, h), 0)
    d = ImageDraw.Draw(holes)
    for x, y, r in wheels:
        t = r * TYRE + 2
        d.ellipse([x - t, y - t, x + t, y + t], fill=255)
    for outline in parts:
        d.polygon([tuple(p) for p in outline], fill=255)
    holes = holes.filter(ImageFilter.GaussianBlur(1))
    return Image.composite(Image.new('L', (w, h), 0), mask, holes)


def curves():
    """The launcher's paints, read from lib/widgets/car_view.dart."""
    source = open(os.path.join(ROOT, 'lib/widgets/car_view.dart')).read()
    found = {}
    for name, red, green, blue in re.findall(
        r"PaintColour\(\s*'(\w+)',\s*Color\(0x\w+\),\s*curve: PaintCurve\(\s*"
        r"'(\w+)',\s*'(\w+)',\s*'(\w+)',?\s*\)", source):
        found[name] = [[int(s[i:i + 2], 16) for i in range(0, len(s), 2)]
                       for s in (red, green, blue)]
    return found


def paint(grey, mask, curve):
    """As paintCar in lib/widgets/painted_car.dart."""
    def along(steps, at):
        x = at * (len(steps) - 1)
        i = min(max(int(x), 0), len(steps) - 2)
        return steps[i] + (steps[i + 1] - steps[i]) * (x - i)
    tables = [[round(along(s, v / 255)) for v in range(256)] for s in curve]
    out = []
    for (r, g, b, a), m in zip(grey.getdata(), mask.getdata()):
        light = luma(r, g, b)
        out.append(tuple((c * (255 - m) + tables[i][light] * m) // 255
                         for i, c in enumerate((r, g, b))) + (a,))
    done = Image.new('RGBA', grey.size)
    done.putdata(out)
    return done


def preview(grey, mask, wheels, parts, path):
    w, h = grey.size
    paints = curves()
    gap = 20
    sheet = Image.new('RGBA', (w, h * 3 + gap * 2), (40, 44, 52, 255))
    over = grey.copy()
    red = Image.new('RGBA', (w, h), (255, 40, 40, 255))
    over = Image.composite(Image.blend(over, red, 0.45), over, mask)
    d = ImageDraw.Draw(over)
    font = ImageFont.load_default()
    for x in range(0, w, 50):
        d.line([x, 0, x, h], fill=(80, 200, 255, 90 if x % 100 else 160))
        if x % 100 == 0:
            d.text((x + 2, 2), str(x), fill=(80, 200, 255, 255), font=font)
    for y in range(0, h, 50):
        d.line([0, y, w, y], fill=(80, 200, 255, 90 if y % 100 else 160))
        if y % 100 == 0:
            d.text((2, y + 2), str(y), fill=(80, 200, 255, 255), font=font)
    for x, y, r in wheels:
        for k, c in [(1, (255, 255, 0, 255)), (TYRE, (0, 255, 120, 255))]:
            d.ellipse([x - r * k, y - r * k, x + r * k, y + r * k], outline=c, width=2)
    for outline in parts:
        d.polygon([tuple(p) for p in outline], outline=(255, 255, 0, 255), width=2)
    sheet.alpha_composite(over, (0, 0))
    for i, name in enumerate(['red', 'white']):
        sheet.alpha_composite(paint(grey, mask, paints[name]), (0, (h + gap) * (i + 1)))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sheet.save(path)


def main(args):
    flip = '--flip' in args
    args = [a for a in args if a != '--flip']
    if not 1 <= len(args) <= 2:
        stop(__doc__)
    car = args[0]
    if not re.fullmatch(r'[a-z0-9]+(_[a-z0-9]+)+', car):
        stop(f'"{car}" isn\'t a car id. Use make_model_year, like toyota_vitz_2010.')
    folder = os.path.join(ROOT, 'assets/cars', car)
    notes = os.path.join(ROOT, 'tool/cars', car + '.json')
    if len(args) == 2:
        grey = make_grey(os.path.expanduser(args[1]), flip)
        os.makedirs(folder, exist_ok=True)
        grey.save(os.path.join(folder, 'grey.webp'), quality=88, method=6)
        brand, model, year = (car.split('_') + [''])[:3]
        os.makedirs(os.path.dirname(notes), exist_ok=True)
        with open(notes, 'w') as f:
            json.dump({
                'brand': brand.capitalize(),
                'model': model.capitalize(),
                'from': int(year) if year.isdigit() else 2000,
                'to': int(year) if year.isdigit() else 2000,
                'paints': ['white', 'silver', 'black', 'red', 'blue'],
                'wheels': guess_wheels(grey),
                'not_paint': [],
            }, f, indent=1)
            f.write('\n')
        print(f'Made {folder}/grey.webp and {notes} (wheels are a guess).')
    elif not os.path.exists(notes):
        stop(f'No {notes} yet: give the photo too.')
    grey = Image.open(os.path.join(folder, 'grey.webp')).convert('RGBA')
    with open(notes) as f:
        info = json.load(f)
    mask = make_mask(grey, info['wheels'], info['not_paint'])
    mask.save(os.path.join(folder, 'paint_mask.webp'), quality=90, method=6)
    shot = os.path.join(ROOT, 'build/new_car', car + '.png')
    preview(grey, mask, info['wheels'], info['not_paint'], shot)
    w, h = grey.size
    sizes = sum(os.path.getsize(os.path.join(folder, n))
                for n in ('grey.webp', 'paint_mask.webp'))
    (lx, ly, lr), (rx, ry, rr) = sorted(info['wheels'])
    known = set(curves()) | {'grey'}
    unknown = [p for p in info['paints'] if p not in known]
    if unknown:
        print(f'Not a launcher paint: {", ".join(unknown)}. '
              f'There are: {", ".join(sorted(known))}.')
    print(f'Made {folder}/paint_mask.webp ({sizes / 1e6:.2f} MB for both).')
    print(f'Check the preview: {shot}')
    print('\nAdd to lib/services/car_list.dart, and to builtInCars:\n')
    paints = ''.join(f"    '{p}': '{p.capitalize()}',\n" for p in info['paints'])
    name = re.sub(r'_(\w)', lambda m: m[1].upper(), car)
    print(f"""const {name} = ListedCar(
  id: '{car}',
  brand: '{info['brand']}',
  model: '{info['model']}',
  from: {info['from']},
  to: {info['to']},
  folder: 'assets/cars/{car}',
  // Measured on the {w} × {h} photo.
  wheels: [
    {lx} / {w}, {ly} / {h}, {lr} / {w}, //
    {rx} / {w}, {ry} / {h}, {rr} / {w},
  ],
  paints: {{
{paints}  }},
);""")
    print(f'\nAnd to pubspec.yaml, under assets:\n\n    - assets/cars/{car}/\n')


if __name__ == '__main__':
    main(sys.argv[1:])
