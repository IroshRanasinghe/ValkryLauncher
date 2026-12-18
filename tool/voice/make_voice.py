#!/usr/bin/env python3
"""Records the welcome voice clips and makes the chimes.

Reads tool/voice/phrases.json (written by test/welcome_voice_test.dart) and
writes:
  tool/voice/clips/<speaker>/<id>.ogg and its lengths.json (milliseconds of
      each clip, for "About N seconds"): the voice downloads, published with
      tool/voice/publish_voice.sh
  assets/voice/chime_<name>.ogg and assets/voice/chimes.json: in the app

The voices come from Kokoro (Apache-2.0, free for commercial use), run
offline with kokoro-onnx. Needs Python 3.10+:

    uv venv --python 3.12 .venv-voice
    uv pip install --python .venv-voice/bin/python kokoro-onnx soundfile numpy
    # Model files: https://github.com/thewh1teagle/kokoro-onnx/releases
    #   kokoro-v1.0.fp16.onnx and voices-v1.0.bin
    .venv-voice/bin/python tool/voice/make_voice.py \
        --model kokoro-v1.0.fp16.onnx --voices voices-v1.0.bin

Only clips that are missing are recorded; pass --all to record every one.
"""

import argparse
import json
import pathlib

import numpy as np
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parents[2]
PHRASES = ROOT / "tool" / "voice" / "phrases.json"
CHIMES = ROOT / "assets" / "voice"
CLIPS = ROOT / "tool" / "voice" / "clips"
RATE = 24000


def trim(wave: np.ndarray, floor: float = 0.01, keep: float = 0.04) -> np.ndarray:
    """Cuts the silence at both ends, keeping a short breath of it."""
    loud = np.where(np.abs(wave) > floor)[0]
    if loud.size == 0:
        return wave
    pad = int(keep * RATE)
    return wave[max(0, loud[0] - pad): loud[-1] + pad]


def fade(wave: np.ndarray, seconds: float = 0.01) -> np.ndarray:
    n = min(len(wave) // 2, int(seconds * RATE))
    if n:
        ramp = np.linspace(0.0, 1.0, n)
        wave[:n] *= ramp
        wave[-n:] *= ramp[::-1]
    return wave


def level(wave: np.ndarray, peak: float) -> np.ndarray:
    top = np.max(np.abs(wave)) or 1.0
    return wave * (peak / top)


def bell(freq: float, seconds: float, decay: float, bright: float = 0.35) -> np.ndarray:
    """A struck bell: a few partials, each dying away."""
    t = np.arange(int(seconds * RATE)) / RATE
    tone = np.zeros_like(t)
    for ratio, amp, rate in ((1.0, 1.0, 1.0), (2.0, bright, 1.6), (3.0, bright * 0.4, 2.4), (4.2, bright * 0.15, 3.5)):
        tone += amp * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t * rate / decay)
    attack = np.minimum(1.0, t / 0.006)
    return tone * attack


def chime(name: str) -> np.ndarray:
    """Our own chimes, drawn from notes (nothing recorded or copied)."""
    if name == "twoTone":
        notes, step, length, decay, bright = [659.25, 523.25], 0.62, 1.7, 0.75, 0.35
    elif name == "rising":
        notes, step, length, decay, bright = [523.25, 659.25, 783.99], 0.26, 1.3, 0.55, 0.3
    elif name == "soft":
        notes, step, length, decay, bright = [880.0], 0.0, 1.3, 0.5, 0.12
    else:
        raise ValueError(name)
    total = int((step * (len(notes) - 1) + length) * RATE) + RATE // 10
    out = np.zeros(total)
    for i, f in enumerate(notes):
        start = int(i * step * RATE)
        b = bell(f, length, decay, bright)
        out[start: start + len(b)] += b
    return fade(level(out, 0.6), 0.02)


def write(path: pathlib.Path, wave: np.ndarray) -> int:
    path.parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(path), wave.astype(np.float32), RATE, format="OGG", subtype="VORBIS", compression_level=0.75)
    return round(len(wave) * 1000 / RATE)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True)
    ap.add_argument("--voices", required=True)
    ap.add_argument("--speed", type=float, default=0.95)
    ap.add_argument("--all", action="store_true", help="record every clip again")
    ap.add_argument("--only", help="only these clip ids, comma separated")
    args = ap.parse_args()

    spec = json.loads(PHRASES.read_text())

    chime_ms = {name: write(CHIMES / f"chime_{name}.ogg", chime(name)) for name in spec["chimes"]}
    (CHIMES / "chimes.json").write_text(json.dumps(chime_ms, indent=2, sort_keys=True) + "\n")

    from kokoro_onnx import Kokoro

    kokoro = Kokoro(args.model, args.voices)
    only = set(args.only.split(",")) if args.only else None
    for speaker, model in spec["voices"].items():
        folder = CLIPS / speaker
        lengths_file = folder / "lengths.json"
        mine = json.loads(lengths_file.read_text()) if lengths_file.exists() else {}
        # Clips no longer in the script go.
        for old in folder.glob("*.ogg") if folder.exists() else []:
            if old.stem not in spec["phrases"]:
                old.unlink()
                mine.pop(old.stem, None)
        for clip, text in spec["phrases"].items():
            path = folder / f"{clip}.ogg"
            if only is not None and clip not in only:
                continue
            if only is None and path.exists() and not args.all and clip in mine:
                continue
            wave, rate = kokoro.create(text, voice=model, speed=args.speed, lang="en-us")
            assert rate == RATE, rate
            wave = fade(level(trim(np.asarray(wave, dtype=np.float64)), 0.9))
            mine[clip] = write(path, wave)
            print(f"{speaker}/{clip}: {text}")
        kept = {k: mine[k] for k in spec["phrases"] if k in mine}
        lengths_file.write_text(json.dumps(kept, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
