"""Builds a turning car from 7 pictures of any car, after checking the pictures.

Put the 7 pictures in one folder, background removed (transparent PNG or WebP):

    right.png        right side, car pointing right
    left.png         left side, car pointing left
    front.png        straight front
    rear.png         straight rear
    top.png          from above, car pointing left
    front_right.png  front three-quarter from the right (the front and the right side)
    front_left.png   front three-quarter from the left (the front and the left side)

Two more can be added, the rear three-quarters:

    rear_right.png   rear three-quarter from the right (the rear and the right side)
    rear_left.png    rear three-quarter from the left (the rear and the left side)

The three-quarter pictures can be left out: the car is then built from the
five straight views without being checked against them. Those given are only
checked against the car turned to their angle (45, 135, 225, 315 degrees): they
are not shown, as a photo between the turned frames makes the car jump.

    python3 -m venv venv && venv/bin/pip install numpy pillow scipy
    venv/bin/python tool/car_turn/any_car.py <folder> --name "Toyota Vitz" --year 2015 [--out <folder>] [--force]

The five straight views make the shape: the car is cut into thin flat slices,
one per pixel row. The side pictures give each slice its length, the front and
rear pictures its width, the top picture how round its corners are. The
pictures are then wrapped around it. The two three-quarter pictures are only
used to check the result: the car is turned to the same angle and compared.

Writes to <out> (default <folder>/car):
    <name>.car        everything below in one file: send this to the buyer
    grey.webp left.webp car_front.webp car_rear.webp   the straight views, 1200 x 474
    car_turn/NNN.webp the car every 5 degrees (not 0, 90, 180, 270: the photos are used)
    car_move/NNN.webp every degree, small, shown while it turns
    check.png         your three-quarter pictures next to the turned car
    report.txt        what was checked

Unlike render.py (the Aqua's), nothing here is measured by hand: the wheels, the
mirrors and the corners are found in the pictures. Mirrors are left out of the
shape; they stay painted on the side.
"""
import argparse, os, re, sys, zipfile
import multiprocessing as mp
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import (gaussian_filter1d as G, gaussian_filter, median_filter,
                           distance_transform_edt, label, binary_fill_holes)

# Every picture is 1200 x 474, as the app's Aqua: the car as long as fits, standing on the bottom.
W, H, LEN, PAD, SC = 1200, 474, 1176, 4, 2   # size, longest car, margin, supersampling
CX = W / 2
VIEWS = {
    'right': 'right side (car pointing right)',
    'left': 'left side (car pointing left)',
    'front': 'front',
    'rear': 'rear',
    'top': 'top (car pointing left)',
    'front_right': 'front three-quarter from the right',
    'front_left': 'front three-quarter from the left',
    'rear_left': 'rear three-quarter from the left',
    'rear_right': 'rear three-quarter from the right',
}
OPTIONAL = ('front_right', 'front_left', 'rear_left', 'rear_right')
ANGLE = {'front_right': 45, 'front_left': 135, 'rear_left': 225, 'rear_right': 315}
SOLID = 230      # alpha above this is the car; below can be a soft ground shadow


# ---------------------------------------------------------------- the report
class Report:
    def __init__(self):
        self.lines, self.problems = [], 0

    def ok(self, text):
        self.lines.append('  ok       ' + text)

    def note(self, text):
        self.lines.append('  check    ' + text)

    def bad(self, text):
        self.lines.append('  PROBLEM  ' + text)
        self.problems += 1

    def head(self, text):
        self.lines.append('\n' + text)

    def compare(self, what, a, b, warn, fail):
        """How far apart two measurements are, as a % of the bigger one."""
        d = abs(a - b) / max(a, b) * 100
        text = f'{what}: {d:.1f}% apart'
        (self.bad if d > fail else self.note if d > warn else self.ok)(text)
        return d

    def text(self):
        return '\n'.join(self.lines).strip() + '\n'


# ---------------------------------------------------------------- loading
def find(folder, name):
    for ext in ('.png', '.webp'):
        p = os.path.join(folder, name + ext)
        if os.path.exists(p):
            return p
    return None


def solid(im):
    return np.asarray(im.getchannel('A')) > SOLID


def crop(im):
    """The picture cut down to the car itself."""
    m = solid(im)
    ys, xs = np.where(m)
    return im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))


def fill_holes(im):
    """Small see-through holes inside the car, left where its background was
    cut out (a shiny mirror, a gap between spokes): filled with the colours
    around them. Seen through, they show the screen behind, and one in a rim
    goes round with it. Returns the picture and how many were filled."""
    a = np.asarray(im).astype(np.float32)
    m = a[..., 3] > SOLID
    parts, n = label(binary_fill_holes(m) & ~m)
    if not n:
        return im, 0
    small = np.bincount(parts.ravel()) < .002 * m.sum()
    small[0] = False
    fill = small[parts]
    if not fill.any():
        return im, 0
    ys, xs = np.where(fill)
    y0, y1, x0, x1 = max(ys.min() - 8, 0), ys.max() + 9, max(xs.min() - 8, 0), xs.max() + 9
    b, f, k = a[y0:y1, x0:x1].copy(), fill[y0:y1, x0:x1], m[y0:y1, x0:x1]
    i = distance_transform_edt(~k, return_distances=False, return_indices=True)
    rgb = b[..., :3][i[0], i[1]]
    for _ in range(12):               # smooth the nearest colours across each hole
        rgb = np.where(f[..., None], gaussian_filter(rgb, (1.5, 1.5, 0)), rgb)
    b[..., :3] = np.where(f[..., None], rgb, b[..., :3])
    b[..., 3] = np.where(f, 255, b[..., 3])
    a = a.copy()
    a[y0:y1, x0:x1] = b
    return Image.fromarray(a.round().astype(np.uint8), 'RGBA'), int(small.sum())


def load_all(folder, rep):
    rep.head('Pictures')
    ims = {}
    for name, what in VIEWS.items():
        p = find(folder, name)
        if not p:
            if name in OPTIONAL:
                rep.note(f'{what}: {name}.png is missing, so the 3D car is not checked against it')
                continue
            rep.bad(f'{what}: {name}.png is missing')
            continue
        im = Image.open(p)
        if 'A' not in im.getbands():
            rep.bad(f'{what}: the background is not removed (the picture has no transparency)')
            continue
        im = im.convert('RGBA')
        a = np.asarray(im.getchannel('A'))
        m = a > SOLID
        if m.mean() > 0.97 or (a < 20).mean() < 0.03:
            rep.bad(f'{what}: the background is not removed')
            continue
        if m.sum() < 5000:
            rep.bad(f'{what}: the car is too small or missing')
            continue
        edge = np.r_[m[0], m[-1], m[:, 0], m[:, -1]]
        if edge.mean() > 0.01:
            rep.note(f'{what}: the car touches the edge of the picture: is part of it cut off?')
        parts, n = label(m)
        if n > 1:
            sizes = np.bincount(parts.ravel())[1:]
            if sizes.max() < 0.97 * sizes.sum():
                rep.bad(f'{what}: there is more than the car in the picture')
                continue
        if min(im.size) < 300:
            rep.note(f'{what}: small picture ({im.size[0]}x{im.size[1]}); 1200 wide or more looks best')
        im, holes = fill_holes(im)
        if holes:
            rep.note(f'{what}: {holes} small see-through hole{"s" if holes > 1 else ""} in the car filled in')
        ims[name] = im
        rep.ok(f'{what}: {im.size[0]}x{im.size[1]}, background removed')
    return ims


# ---------------------------------------------------------------- measuring
def widths_by_row(m):
    out = np.zeros(m.shape[0])
    for r in range(m.shape[0]):
        x = np.where(m[r])[0]
        if len(x):
            out[r] = x[-1] - x[0] + 1
    return out


def body_width(m):
    """Width of the body from the front or rear, without the door mirrors:
    measured low down, where the doors and bumper are."""
    w = widths_by_row(m)
    h = len(w)
    return float(np.median(w[int(h * .55):int(h * .85)]))


def top_widths(m):
    """Width of the top view along the car (front on the left), lightly smoothed."""
    w = np.array([np.ptp(np.where(c)[0]) + 1 if c.any() else 0 for c in m.T], float)
    return median_filter(w, size=max(3, int(len(w) * .05)) | 1, mode='nearest')


def top_body(tw):
    """The body's width from above. Measured on the rear half only: the
    door mirrors stick out from the front half."""
    return float(tw[len(tw) // 2:].max())


def bump(t):
    """How long a narrow part sticking out of one end is (a spare wheel on the
    tailgate, a tow bar), from that end's top widths divided by the body's.
    0 when the end just rounds off."""
    n = len(t)
    full = np.where(t >= .65)[0]
    k = int(full[0]) if len(full) else 0
    if k < n * .02 or np.median(t[k // 2:k]) > .55:
        return 0
    return k


def find_wheels(m):
    """The two tyres in a side mask (car pointing right): where the car reaches
    lower than its sill. Returns [(x, y, r)] rear first, in the mask's pixels."""
    h, w = m.shape
    low = np.array([np.where(m[:, x])[0].max() if m[:, x].any() else -1 for x in range(w)])
    sill = np.median(low[int(w * .35):int(w * .65)])
    out = []
    for lo, hi in ((0, w // 2), (w // 2, w)):
        cols = [x for x in range(lo, hi) if low[x] > sill + 3]
        if not cols:
            return None
        runs, start = [], cols[0]
        for a, b in zip(cols, cols[1:] + [None]):
            if b != a + 1:
                runs.append((start, a))
                start = b
        x1, x2 = max(runs, key=lambda r: r[1] - r[0])
        bottom = low[x1:x2 + 1].max()
        lowest = [x for x in range(x1, x2 + 1) if low[x] >= bottom - 1]
        cx, deep = float(np.mean(lowest)), bottom - sill
        if deep < 2:
            return None
        # a circle fitted to the tyre's two sides below the sill: not its
        # bottom, where the shadow on the ground makes it look wider, nor just
        # under the sill, where a running board or a bumper can hang down
        xs, ys = [], []
        c = int(round(cx))
        for y in range(int(sill + .2 * deep), int(bottom - .3 * deep)):
            if not m[y, c]:
                continue
            i = j = c
            while i > 0 and m[y, i - 1]:
                i -= 1
            while j < w - 1 and m[y, j + 1]:
                j += 1
            xs += [i, j]
            ys += [y, y]
        xs, ys = np.array(xs, float), np.array(ys, float)
        if len(xs) < 6:
            return None
        A = np.c_[2 * xs, 2 * ys, np.ones(len(xs))]
        (fx, fy, c0), *_ = np.linalg.lstsq(A, xs * xs + ys * ys, rcond=None)
        r = float(np.sqrt(c0 + fx * fx + fy * fy))
        out.append((float(fx), float(fy), r))
    return out


def circle(xs, ys):
    """The circle through points, least squares: (x, y, r)."""
    A = np.c_[2 * xs, 2 * ys, np.ones(len(xs))]
    (fx, fy, c0), *_ = np.linalg.lstsq(A, xs * xs + ys * ys, rcond=None)
    return float(fx), float(fy), float(np.sqrt(c0 + fx * fx + fy * fy))


def on_rims(im, wheels):
    """Each wheel centred on its rim: the app turns the rim about this point,
    and a few pixels off it goes round off-centre, its own edge showing beside
    it. The tyre's outline can't give it: the arch above and the shadow below
    blur it. The rim's bright edge against the black tyre is sharp. The tyre's
    size is then from that centre down to its bottom. Wheels whose rim can't
    be told from the tyre (dark rims) are left as they are."""
    a = np.asarray(im).astype(np.float32)
    luma = a[..., :3] @ np.array([.299, .587, .114], np.float32)
    m = a[..., 3] > SOLID
    h, w = luma.shape
    out = []
    for x, y, r in wheels:
        t = np.linspace(0, 2 * np.pi, 360, endpoint=False)
        d = np.linspace(.25, 1.05, 160) * r
        px = np.clip((x + np.outer(np.cos(t), d)).round().astype(int), 0, w - 1)
        py = np.clip((y + np.outer(np.sin(t), d)).round().astype(int), 0, h - 1)
        v = luma[py, px]
        rim, tyre = np.percentile(v[:, :40], 90), np.median(v[:, -30:])
        if rim - tyre < 40:
            out.append((x, y, r))
            continue
        mid = (rim + tyre) / 2
        xs, ys = [], []
        for i in range(len(t)):
            hi = np.where(v[i] > mid)[0]
            # the outermost bright point, with only dark tyre past it
            if len(hi) and v[i, hi.max() + 1:].max(initial=0) < mid and hi.max() < len(d) - 5:
                xs.append(px[i, hi.max()])
                ys.append(py[i, hi.max()])
        xs, ys = np.array(xs, float), np.array(ys, float)
        if len(xs) < 90:
            out.append((x, y, r))
            continue
        for _ in range(4):            # drop what isn't on the edge: a spoke, a letter on the tyre
            cx, cy, rr = circle(xs, ys)
            res = np.abs(np.hypot(xs - cx, ys - cy) - rr)
            keep = res < max(2.5 * np.median(res), 1)
            xs, ys = xs[keep], ys[keep]
        cx, cy, rr = circle(xs, ys)
        cols = m[:, max(int(cx - .1 * r), 0):int(cx + .1 * r) + 1]
        bottom = np.where(cols.any(1))[0].max()
        if len(xs) < 90 or not .4 * r < rr < .9 * r or np.hypot(cx - x, cy - y) > .2 * r:
            out.append((x, y, r))
            continue
        out.append((cx, cy, float(bottom - cy)))
    return out


def iou(a, b):
    return (a & b).sum() / max((a | b).sum(), 1)


def fit(mask_im, size):
    """A cropped picture's mask stretched to size (w, h)."""
    return np.asarray(mask_im.resize(size, Image.BILINEAR)) > 127


def mask_im(im):
    return Image.fromarray((solid(im) * 255).astype(np.uint8))


def median_colour(im):
    a = np.asarray(im).reshape(-1, 4)
    a = a[a[:, 3] > SOLID][:, :3].astype(float)
    lum = a[:, 0] * .299 + a[:, 1] * .587 + a[:, 2] * .114
    # leave out the darkest third (glass, tyres, shadows): what is left is mostly paint
    return np.median(a[lum > np.percentile(lum, 33)], axis=0)


# ---------------------------------------------------------------- the checks
def check(ims, rep):
    rep.head('Do the pictures match each other?')
    c = {k: crop(v) for k, v in ims.items()}
    R, L, F, B, T = c['right'], c['left'], c['front'], c['rear'], c['top']

    # direction and lying flat
    if R.width < R.height * 1.6:
        rep.bad('right side: does not look like a side view (too tall for its length)')
    if L.width < L.height * 1.6:
        rep.bad('left side: does not look like a side view (too tall for its length)')
    if T.width < T.height * 1.4:
        rep.bad('top: the car must lie across the picture, pointing left')

    # left = right mirrored
    rep.compare('right and left side, length to height', R.width / R.height, L.width / L.height, 2.5, 5)
    size = R.size
    mr = fit(mask_im(R), size)
    ml = fit(mask_im(L.transpose(Image.FLIP_LEFT_RIGHT)), size)
    ml_wrong = fit(mask_im(L), size)
    s, s_wrong = iou(mr, ml), iou(mr, ml_wrong)
    if s_wrong > s + .02:
        rep.bad(f'left side: points the wrong way (it must point left); '
                f'matches the right side {s_wrong*100:.0f}% when turned round')
    elif s < .90:
        rep.bad(f'left and right side outlines match only {s*100:.0f}% (should be 95% or more)')
    elif s < .95:
        rep.note(f'left and right side outlines match {s*100:.0f}% (95% or more is best)')
    else:
        rep.ok(f'left and right side outlines match {s*100:.0f}%')
    wr, wl = find_wheels(mr), find_wheels(ml)
    if not wr:
        rep.bad('right side: found no wheels: are both tyres showing, at the bottom?')
    if not wl:
        rep.bad('left side: found no wheels: are both tyres showing, at the bottom?')
    if wr and wl:
        d = max(abs(a[0] - b[0]) for a, b in zip(wr, wl)) / size[0] * 100
        (rep.bad if d > 3 else rep.note if d > 1.5 else rep.ok)(
            f'wheels on the left and right side: {d:.1f}% of the length apart')
        base = (wr[1][0] - wr[0][0]) / size[0]
        if not .5 < base < .8:
            rep.note(f'right side: the wheels are {base*100:.0f}% of the length apart: '
                     f'usually 55-70%. Is the picture right?')

    # front and rear
    mf, mb = solid(F), solid(B)
    bf, bb = body_width(mf), body_width(mb)
    rep.compare('front and rear, width to height', bf / F.height, bb / B.height, 4, 8)

    # sizes across the views, all in the right side's units (its length = 1)
    length = 1.0
    height = R.height / R.width
    tw = top_widths(solid(T))
    width_top = top_body(tw) / T.width
    width_front = bf / F.height * height
    width_rear = bb / B.height * height
    # the width comes from the front and rear pictures; the top only gives the corners
    rep.compare('car width from the top and from the front', width_top, width_front, 5, 15)
    rep.compare('car width from the top and from the rear', width_top, width_rear, 5, 15)
    if not .33 < width_top / length < .55:
        rep.note(f'the car is {width_top*100:.0f}% as wide as it is long: usually 38-48%')

    # colour
    base = median_colour(R)
    for k in ('left', 'front', 'rear', 'top', *OPTIONAL):
        if k not in c:
            continue
        d = np.abs(median_colour(c[k]) - base).max()
        what = VIEWS[k]
        if d > 45:
            rep.bad(f'{what}: looks a different colour from the right side')
        elif d > 25:
            rep.note(f'{what}: colour a little different from the right side')
    rep.ok('colours compared')
    if wr:
        wr = on_rims(R.resize(size), wr)
    return c, wr


# ---------------------------------------------------------------- the shape
def bleed(a):
    """Fill the see-through part with the nearest car colour, so sampling at
    the edge doesn't pick up a dark or light fringe."""
    i = distance_transform_edt(a[..., 3] < 235, return_distances=False, return_indices=True)
    a[..., :3] = a[i[0], i[1], :3]
    return a


class Car:
    def __init__(self, c, wheels_px):
        R = c['right']
        k = min(LEN / R.width, (H - 2 * PAD) / R.height)
        self.k = k
        self.L = R.width * k                 # the car's length on the picture
        self.hc = round(R.height * k)
        self.y0 = H - PAD - self.hc          # its roof
        self.H = H
        hc, y0 = self.hc, self.y0

        def canvas(im, w, x0):
            out = Image.new('RGBA', (W * SC, H * SC))
            out.paste(im.resize((round(w * SC), hc * SC), Image.LANCZOS), (round(x0 * SC), y0 * SC))
            return out

        x0 = (W - self.L) / 2
        self.x0 = x0
        right = canvas(R, self.L, x0)
        left = canvas(c['left'].transpose(Image.FLIP_LEFT_RIGHT), self.L, x0)
        fw = c['front'].width * hc / c['front'].height
        bw = c['rear'].width * hc / c['rear'].height
        front = canvas(c['front'], fw, CX - fw / 2)
        rear = canvas(c['rear'], bw, CX - bw / 2)
        self.views = {'side': right, 'left': left, 'front': front, 'rear': rear}
        self.side = bleed(np.asarray(right).astype(np.float32).copy())
        self.left = bleed(np.asarray(left).astype(np.float32).copy())
        self.front = bleed(np.asarray(front).astype(np.float32).copy())
        self.rear = bleed(np.asarray(rear).astype(np.float32).copy())
        self.wheels = [(x * k + x0, y * k + y0, r * k) for x, y, r in wheels_px]
        self.wheels_px = wheels_px

        # half widths per row, from the front (nose end) and the rear
        self.Ff = self.halves(np.asarray(front)[..., 3] > SOLID)
        self.Fr = self.halves(np.asarray(rear)[..., 3] > SOLID)

        # how the plan narrows at each end, from the top view (front on the left)
        t = solid(c['top'])
        tw = top_widths(t)
        n = len(tw)
        body = top_body(tw)
        cut = int(n * .3)
        # a narrow part sticking out of an end is shaped on its own, where it
        # is; the rows that end before it round off like the rest of the body
        ef, er = np.minimum(tw / body, 1), np.minimum(tw[::-1] / body, 1)
        kf, kr = bump(ef), bump(er)
        self.bf, self.br = kf * self.L / n, kr * self.L / n
        self.Pf, self.Pr = ef[:max(kf, 2)], er[:max(kr, 2)]
        tf = np.minimum(np.maximum.accumulate(tw[kf:kf + cut]) / body, 1)
        tr = np.minimum(np.maximum.accumulate(tw[::-1][kr:kr + cut]) / body, 1)
        self.Tf, self.Tr = G(tf, 1), G(tr, 1)
        self.dt = np.arange(cut) * self.L / n

        # the sill: the lowest row where the body is still one piece
        m = np.asarray(right)[..., 3] > SOLID
        self.mask = m
        self.sill = min(y - .8 * r for _, y, r in self.wheels) if self.wheels else H

        # the tyres' outer face: how wide the car is at the bottom of the tyres,
        # where the front and rear pictures show nothing but the tyres
        self.tyre_out, self.tyre_in = 10, 8
        if self.wheels:
            lo = [round((y + .3 * r) * SC) for _, y, r in self.wheels]
            hi = [round((y + .9 * r) * SC) for _, y, r in self.wheels]
            ws = [max(self.Ff[i], self.Fr[i]) for a, b in zip(lo, hi) for i in range(a, b)]
            ws = [w for w in ws if w > 0]
            if ws:
                self.tyre_out = float(np.median(ws))
                self.tyre_in = self.tyre_out * (1 - .22)

    def halves(self, m):
        """Half the width of each row, door mirrors taken out: above the
        doors no row may be wider than the rows below it."""
        w = widths_by_row(m) / SC / 2
        h0, h1 = self.y0 * SC, (self.y0 + self.hc) * SC
        body = float(np.median(w[h0 + int((h1 - h0) * .55):h0 + int((h1 - h0) * .85)]))
        w = np.minimum(w, body)
        mid = h0 + int((h1 - h0) * .7)
        w[:mid] = np.minimum.accumulate(w[:mid][::-1])[::-1]
        live = w > 0
        w[live] = G(w, 2)[live]
        return w

    def tf(self, d):
        return np.where(d >= self.dt[-1], 1, np.interp(d, self.dt, self.Tf))

    def tr(self, d):
        return np.where(d >= self.dt[-1], 1, np.interp(d, self.dt, self.Tr))


def runs(m):
    d = np.diff(np.r_[0, m.astype(int), 0])
    return list(zip(np.where(d == 1)[0] / SC, np.where(d == -1)[0] / SC))


def samp(im, x, r):
    x = np.clip(x * SC, 0, W * SC - 1.01)
    i = x.astype(int)
    f = (x - i)[:, None]
    return im[r, i] * (1 - f) + im[r, i + 1] * f


def dense(P, step=.3):
    d = np.hypot(*np.diff(P, axis=0).T)
    s = np.r_[0, np.cumsum(d)]
    q = np.arange(0, s[-1], step)
    return np.c_[np.interp(q, s, P[:, 0]), np.interp(q, s, P[:, 1])]


def normals(P, sm):
    T = np.c_[G(P[:, 0], sm, mode='wrap'), G(P[:, 1], sm, mode='wrap')]
    d = np.roll(T, -1, 0) - np.roll(T, 1, 0)
    n = np.c_[-d[:, 1], d[:, 0]] / (np.hypot(*d.T) + 1e-9)[:, None]
    return n * np.sign((n * (P - P.mean(0))).sum(1).mean())


def side_colour(car, P, r):
    """The right side photo on the right (y > 0), the left one on the left."""
    cr = samp(car.side, P[:, 0], r)[:, :3]
    cl = samp(car.left, P[:, 0], r)[:, :3]
    return np.where(P[:, 1:2] > 0, cr, cl)


def build(car, r):
    """The coloured outline of one slice: x, y, normal x, normal y,
    then side, front and rear colour and how much each counts."""
    z = r / SC
    hz = (z - car.y0) / car.hc          # 0 at the roof, 1 at the ground
    out = []
    if car.wheels and z > max(y + rr for _, y, rr in car.wheels) + 1:
        return out                    # below the tyres: only the ground shadow
    Ff, Fr = car.Ff[r], car.Fr[r]
    yo, yi = car.tyre_out, car.tyre_in
    discs = []                        # the part of each wheel on this row
    for cx, cy, rr in car.wheels:
        h = rr * rr - (z - cy) ** 2
        if h > 0:
            discs.append((cx - h ** .5, cx + h ** .5))
    for a, b in discs:
        out.extend(tyre(car, r, a, b, yo, yi))
    for a, b in runs(car.mask[r]):
        if b - a < 3:
            continue
        if z > car.sill and any(a - 2 <= x <= b + 2 for x, _, _ in car.wheels) and b - a < car.L * .35:
            continue                  # only a tyre: drawn above, as part of its wheel
        if Ff < 2 and Fr < 2:
            continue                  # an antenna or such: too thin to show
        x = np.unique(np.r_[np.linspace(a, min(a + 60, (a + b) / 2), 200), np.linspace(a, b, 700),
                            np.linspace(max(b - 60, (a + b) / 2), b, 200)])
        f = np.clip((x - a) / max(b - a, 1), 0, 1)
        F = np.maximum(Fr * (1 - f) + Ff * f, 1)
        K = np.interp(hz, [.3, .45, .6], [2.4, 1.6, 1.3])   # the cabin is rounder than the bumpers
        rear, front = car.x0 + car.br, car.x0 + car.L - car.bf
        y = F * np.minimum(car.tf((min(b, front) - x).clip(0) * K),
                           car.tr((x - max(a, rear)).clip(0) * K))
        for d, size, P_ in ((x - car.x0, car.br, car.Pr), (car.x0 + car.L - x, car.bf, car.Pf)):
            if size:
                inb = d < size
                y[inb] = np.minimum(y[inb], F[inb] * np.interp(d[inb], np.linspace(0, size, len(P_)), P_))
        P = np.r_[np.c_[x, y], np.c_[x[::-1], -y[::-1]], [[x[0], y[0]]]]
        P = dense(P)
        N = normals(P, 14)
        ws = np.abs(N[:, 1]) ** 5
        wf = np.clip(N[:, 0], 0, 1) ** 5
        wr = np.clip(-N[:, 0], 0, 1) ** 5
        up = 3.5 if hz > .6 else 1.6
        tot = np.c_[ws + 1e-5, wf * up + 1e-5, wr * 1.6 + 1e-5]
        cs = side_colour(car, P, r)
        for d0, d1 in discs:          # the wheel arch: the body goes in behind the tyre
            m = (P[:, 0] > d0) & (P[:, 0] < d1) & (np.abs(P[:, 1]) > yi)
            P[m, 1] = np.clip(P[m, 1], -yi, yi)
            cs[m] = 16
            tot[m] = (1, 1e-5, 1e-5)
        cf = samp(car.front, CX - P[:, 1] * max(Ff - 4, 1) / max(Ff, 5), r)[:, :3] if Ff >= 2 else cs
        cr = samp(car.rear, CX + P[:, 1] * max(Fr - 4, 1) / max(Fr, 5), r)[:, :3] if Fr >= 2 else cs
        out.append(np.c_[P, N, cs, cf, cr, tot])
    return out


def tyre(car, r, a, b, yo, yi):
    """One row of a wheel on each side: a flat ring from yi to yo. The outer
    face shows the side picture, the tread and the inner face the front or rear picture's tyre,
    the inner face a little darker."""
    out = []
    for s in (1, -1):
        y0, y1 = sorted((s * yi, s * yo))
        P = dense(np.array([(a, y0), (b, y0), (b, y1), (a, y1), (a, y0)], float))
        N = normals(P, 2)
        outer = (N[:, 1] * s > .7)[:, None]
        inner = (N[:, 1] * s < -.7)[:, None]
        ya = np.clip(np.abs(P[:, 1]), yi + 1, yo - 1) * np.sign(P[:, 1])
        cf = samp(car.front, CX - ya, r)[:, :3]
        cr = samp(car.rear, CX + ya, r)[:, :3]
        tread = np.where(N[:, :1] > 0, cf, cr)
        col = np.where(outer, side_colour(car, P, r), np.where(inner, tread * .7, tread))
        out.append(np.c_[P, N, col, col, col, np.ones((len(P), 1)), np.zeros((len(P), 2))])
    return out


CAR = None
ROWS = None


def render(deg):
    car, R = CAR, ROWS
    H = car.H
    t = np.radians(deg)
    c, s = np.cos(t), np.sin(t)
    img = np.zeros((H * SC, W * SC, 4), np.float32)
    for r, parts in enumerate(R):
        if not parts:
            continue
        Q = np.concatenate(parts)
        Q = Q[Q[:, 2] * s + Q[:, 3] * c > 0]
        u = (Q[:, 0] - CX) * c - Q[:, 1] * s + CX
        dep = (Q[:, 0] - CX) * s + Q[:, 1] * c
        v = np.array([abs(c), max(s, 0), max(-s, 0)]) ** 2
        w = (Q[:, 13:16] * v) ** 2.2 + 1e-30
        w /= w.sum(1, keepdims=True)
        col = Q[:, 4:7] * w[:, :1] + Q[:, 7:10] * w[:, 1:2] + Q[:, 10:13] * w[:, 2:]
        o = np.argsort(dep, kind='stable')
        i = np.clip((u[o] * SC).astype(int), 0, W * SC - 1)
        img[r, i, :3] = col[o]
        img[r, i, 3] = 255
    pm = img.copy()
    pm[..., :3] *= pm[..., 3:] / 255
    im = pm.reshape(H, SC, W, SC, 4).mean((1, 3))
    al = im[..., 3:]
    im[..., :3] = np.where(al > 0, im[..., :3] * 255 / np.maximum(al, 1), 0)
    return Image.fromarray(np.clip(im, 0, 255).astype(np.uint8), 'RGBA')


OUT = None


def job(deg):
    im = render(deg)
    if deg % 5 == 0 and deg % 90:
        im.save(f'{OUT}/car_turn/{deg:03d}.webp', quality=86)
    small = (560, round(CAR.H * 560 / W))
    im.convert('RGBa').resize(small, Image.LANCZOS).convert('RGBA').save(
        f'{OUT}/car_move/{deg:03d}.webp', quality=65, alpha_quality=80, method=6)


# ---------------------------------------------------------------- the 3/4 check
def three_quarter(rep, pictures):
    """Turns the car to each three-quarter picture's angle and compares outlines."""
    rep.head('Does the 3D car look like your three-quarter pictures?')
    pairs = []
    for name, deg in ANGLE.items():
        if name not in pictures:
            continue
        ours = crop(render(deg))
        theirs = pictures[name]
        a = mask_im(ours)
        size = a.size
        mo = np.asarray(a) > 127
        mt = fit(mask_im(theirs), size)
        mt_flip = fit(mask_im(theirs.transpose(Image.FLIP_LEFT_RIGHT)), size)
        s, s_flip = iou(mo, mt), iou(mo, mt_flip)
        what = VIEWS[name]
        if s_flip > s + .05:
            rep.bad(f'{what}: it matches better mirrored ({s_flip*100:.0f}% against {s*100:.0f}%): '
                    f'is this picture, or a side picture, the wrong way round?')
        elif s < .75:
            rep.bad(f'{what}: outline matches only {s*100:.0f}% (80% or more is good)')
        elif s < .80:
            rep.note(f'{what}: outline matches {s*100:.0f}% (80% or more is good)')
        else:
            rep.ok(f'{what}: outline matches {s*100:.0f}%')
        pairs.append((theirs, ours, f'{what}: {s*100:.0f}%'))
    return pairs


def sheet(pairs, path):
    cw, ch = 600, 260
    out = Image.new('RGB', (cw * 2, (ch + 24) * len(pairs) + 24), (236, 236, 236))
    d = ImageDraw.Draw(out)
    d.text((10, 6), 'your picture', fill=(0, 0, 0))
    d.text((cw + 10, 6), 'the 3D car turned the same way', fill=(0, 0, 0))
    for i, (theirs, ours, label_) in enumerate(pairs):
        y = 24 + i * (ch + 24)
        d.text((10, y + 4), label_, fill=(0, 0, 0))
        for j, im in enumerate((theirs, ours)):
            im = im.copy()
            im.thumbnail((cw - 20, ch - 20))
            out.paste(im, (j * cw + (cw - im.width) // 2, y + 20 + (ch - 20 - im.height) // 2), im)
    out.save(path)


# ---------------------------------------------------------------- the car file
TYRE = 1.32   # tyre to rim when the rim can't be seen, as MovingPhoto.tyre in the app


def tyre_to_rim(side, wheels):
    """How much bigger the tyre is than the rim, from the side picture: the
    rim is the bright disc in the middle, the tyre the dark ring around it.
    The app turns only the rim; a tall tyre wall turned with it shows a seam."""
    a = np.asarray(side).astype(np.float32)
    luma = a[..., :3] @ np.array([.299, .587, .114], np.float32)
    seen = []
    for x, y, r in wheels:
        t = np.linspace(0, 2 * np.pi, 360, endpoint=False)
        rs = np.linspace(.2, .98, 80) * r
        px = np.clip(((x + np.outer(rs, np.cos(t))) * SC).astype(int), 0, a.shape[1] - 1)
        py = np.clip(((y + np.outer(rs, np.sin(t))) * SC).astype(int), 0, a.shape[0] - 1)
        # the brightest at each radius: the spokes and the rim's edge, not the
        # dark gaps between the spokes
        ring = np.percentile(luma[py, px], 90, axis=1)
        rim, tyre = np.median(ring[:20]), np.median(ring[-15:])
        if rim - tyre < 40:
            continue                                  # dark rims: can't tell them apart
        inside = np.where(ring > (rim + tyre) / 2)[0]
        # a little into the plain black tyre, so no part of the rim stays put
        seen.append(r / (rs[inside.max()] + .03 * r))
    if not seen:
        return TYRE
    return float(np.clip(np.median(seen), 1.15, 2.2))


def pack(name, year, right):
    """One file with everything the app needs: <name>.car, a zip."""
    tyre = tyre_to_rim(CAR.views['side'], CAR.wheels)
    wheels = []
    for x, y, r in CAR.wheels:
        wheels += [x / W, y / CAR.H, r / tyre / W]
    colour = '#%02x%02x%02x' % tuple(int(v) for v in median_colour(right))
    info = ['Car Launcher 3D car', f'Name: {name}']
    if year:
        info.append(f'Year: {year}')
    info += ['Wheels: ' + ' '.join(f'{v:.4f}' for v in wheels), f'Tyre: {tyre:.3f}',
             f'Colour: {colour}']
    slug = re.sub(r'[^a-z0-9]+', '_', f'{name} {year or ""}'.lower()).strip('_')
    path = os.path.join(OUT, slug + '.car')
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_STORED) as z:
        z.writestr('car.txt', '\n'.join(info) + '\n')
        for f in ('grey', 'left', 'car_front', 'car_rear'):
            z.write(f'{OUT}/{f}.webp', f'{f}.webp')
        for d in ('car_turn', 'car_move'):
            for f in sorted(os.listdir(f'{OUT}/{d}')):
                z.write(f'{OUT}/{d}/{f}', f'{d}/{f}')
    return path


# ---------------------------------------------------------------- main
def main():
    global CAR, ROWS, OUT
    p = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    p.add_argument('folder')
    p.add_argument('--name', required=True, help='the car, as the buyer will see it: "Toyota Vitz"')
    p.add_argument('--year', help='its year: 2015')
    p.add_argument('--out')
    p.add_argument('--force', action='store_true', help='build even if the checks find a problem')
    a = p.parse_args()
    OUT = a.out or os.path.join(a.folder, 'car')
    rep = Report()

    def finish(code):
        os.makedirs(OUT, exist_ok=True)
        with open(os.path.join(OUT, 'report.txt'), 'w') as f:
            f.write(rep.text())
        print(rep.text())
        sys.exit(code)

    ims = load_all(a.folder, rep)
    if any(k not in ims for k in VIEWS if k not in OPTIONAL):
        rep.head('Stopped: fix the pictures above and run again.')
        finish(1)
    c, wheels = check(ims, rep)
    if rep.problems and not a.force:
        rep.head(f'Stopped: {rep.problems} problem(s). Fix them, or run with --force to build anyway.')
        finish(1)
    if not wheels:
        rep.head('Stopped: the wheels must be found to build the car.')
        finish(1)

    CAR = Car(c, wheels)
    ROWS = [build(CAR, r) for r in range(CAR.H * SC)]
    os.makedirs(OUT + '/car_turn', exist_ok=True)
    os.makedirs(OUT + '/car_move', exist_ok=True)
    pairs = three_quarter(rep, c)
    if pairs:
        sheet(pairs, os.path.join(OUT, 'check.png'))
    # names as the app reads them; the left side points right, the app turns it round
    names = {'side': 'grey', 'left': 'left', 'front': 'car_front', 'rear': 'car_rear'}
    for k, im in CAR.views.items():
        im.resize((W, CAR.H), Image.LANCZOS).save(f'{OUT}/{names[k]}.webp', quality=90)
    with mp.get_context('fork').Pool(8) as pool:
        pool.map(job, range(360), chunksize=4)
    path = pack(a.name, a.year, c['right'])
    rep.head(f'Car file: {path}  ({os.path.getsize(path) / 1e6:.1f} MB): send it to the buyer with the licence file.')
    rep.head(f'Built: {OUT}' + (f'  ({rep.problems} problem(s) above)' if rep.problems else ''))
    finish(0)


if __name__ == '__main__':
    main()
