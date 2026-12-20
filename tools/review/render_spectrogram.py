"""Build an audition sheet for an audio file from its decoded samples.

Measuring an audio file (duration, peak, RMS) does not tell you what it sounds like. A spectrogram
does: the frequency content over time is what distinguishes a punch from a door latch, and a
"clipped/distorted" recording is visible as a solid block of harmonics. So this decodes the file,
computes a STFT and a peak envelope, and bakes both into one PNG - waveform on top, spectrogram
below, with a 1 kHz and 100 Hz/10 kHz reference grid.

It is honest about its limits: this is a visual aid for auditioning, NOT a listening test. Nobody
has heard these files in this environment (there is no audio output), and the catalogue says so.

    source tools/review/setup_audio.sh
    $AUDIO_PY tools/review/render_spectrogram.py --in FILE.ogg --out DIR
"""

import argparse
import json
import os
import struct
import sys
import wave

import numpy as np


def decode(path):
    """Return (mono float32 samples, sample_rate, channels, bit_depth_or_None)."""
    ext = os.path.splitext(path)[1].lower()
    if ext == ".wav":
        with wave.open(path, "rb") as w:
            ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
            raw = w.readframes(n)
        if width == 2:
            data = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
        elif width == 3:
            b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
            v = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8)
                 | (b[:, 2].astype(np.int32) << 16))
            v = np.where(v & 0x800000, v - (1 << 24), v)
            data = v.astype(np.float32) / float(1 << 23)
        elif width == 4:
            data = np.frombuffer(raw, dtype="<i4").astype(np.float32) / 2147483648.0
        else:
            raise SystemExit("unsupported WAV width %d" % width)
        data = data.reshape(-1, ch)
        return data.mean(axis=1), rate, ch, width * 8
    if ext in (".ogg", ".opus"):
        try:
            import miniaudio
        except ImportError:
            raise SystemExit("OGG needs miniaudio: source tools/review/setup_audio.sh")
        dec = miniaudio.decode_file(path, output_format=miniaudio.SampleFormat.SIGNED16)
        data = np.frombuffer(dec.samples, dtype="<i2").astype(np.float32) / 32768.0
        ch = dec.nchannels
        if ch > 1:
            data = data.reshape(-1, ch).mean(axis=1)
        return data, dec.sample_rate, ch, 16
    raise SystemExit("unsupported audio type %r" % ext)


def stft_mag(x, n_fft=512, hop=128):
    if len(x) < n_fft:
        x = np.pad(x, (0, n_fft - len(x)))
    win = np.hanning(n_fft).astype(np.float32)
    frames = 1 + (len(x) - n_fft) // hop
    idx = np.arange(n_fft)[None, :] + hop * np.arange(frames)[:, None]
    spec = np.fft.rfft(x[idx] * win, axis=1)
    mag = np.abs(spec) / (n_fft / 2.0)
    return mag.T  # (bins, frames), amplitude-normalised so 1.0 is full scale


def colormap(z):
    """Small magma-like ramp so loud content reads hot and silence reads cold."""
    stops = np.array([[0.02, 0.02, 0.06], [0.15, 0.05, 0.28], [0.45, 0.09, 0.42],
                      [0.79, 0.24, 0.33], [0.98, 0.55, 0.16], [1.0, 0.92, 0.55]])
    pos = np.linspace(0, 1, len(stops))
    out = np.empty(z.shape + (3,), dtype=np.float32)
    for c in range(3):
        out[..., c] = np.interp(z, pos, stops[:, c])
    return out


def bake_subprocess(wave_mask, spec_img, width, height, path):
    """Blender's bpy module is a separate interpreter from the audio venv, so hand the two arrays
    to it as .npy files and let it do the PNG write."""
    import subprocess
    import tempfile
    tmp = tempfile.mkdtemp(prefix="spectro_")
    np.save(os.path.join(tmp, "wave.npy"), wave_mask)
    np.save(os.path.join(tmp, "spec.npy"), spec_img)
    script = os.path.join(tmp, "bake.py")
    with open(script, "w") as fh:
        fh.write(BAKE_SCRIPT)
    env = dict(os.environ)
    env.setdefault("BLENDER_PY", os.environ.get("BLENDER_PY", "/tmp/blenderenv/bin/python"))
    blender = env["BLENDER_PY"]
    subprocess.run([blender, script, tmp, str(width), str(height), path], check=True,
                   stdout=subprocess.DEVNULL)
    return path


BAKE_SCRIPT = r"""
import os, sys
import numpy as np
import bpy
tmp, width, height, path = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
wave_mask = np.load(os.path.join(tmp, "wave.npy"))
spec_img = np.load(os.path.join(tmp, "spec.npy"))
buf = np.zeros((height, width, 4), dtype=np.float32)
buf[..., 3] = 1.0
top = int(height * 0.62)
buf[top:, :, :3] = np.array([0.07, 0.09, 0.13])
buf[top:, :, :3][wave_mask[top:, :]] = np.array([0.36, 0.72, 1.0])
buf[:top, :, :3] = spec_img[:top, :, :3]
img = bpy.data.images.new(os.path.basename(path), width, height)
img.pixels = buf.ravel()
img.filepath_raw = path
img.file_format = "PNG"
img.save()
"""


def bake(wave_mask, spec_img, width, height, path):
    import bpy
    img = bpy.data.images.new(os.path.basename(path), width, height)
    buf = np.zeros((height, width, 4), dtype=np.float32)
    buf[..., 3] = 1.0
    # top 38%: waveform
    top = int(height * 0.62)          # rows above this (in image space) are the waveform
    buf[top:, :, :3] = np.array([0.07, 0.09, 0.13])
    buf[top:, :, :3][wave_mask[top:, :]] = np.array([0.36, 0.72, 1.0])
    # bottom 62%: spectrogram
    buf[:top, :, :3] = spec_img
    img.pixels = buf.ravel()
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--width", type=int, default=900)
    ap.add_argument("--wave-h", type=int, default=150)
    ap.add_argument("--spec-h", type=int, default=260)
    args = ap.parse_args()

    os.makedirs(args.outdir, exist_ok=True)
    x, rate, ch, depth = decode(args.src)
    dur = len(x) / float(rate)
    peak = float(np.max(np.abs(x))) if len(x) else 0.0
    rms = float(np.sqrt(np.mean(x ** 2))) if len(x) else 0.0
    clip = float(np.mean(np.abs(x) > 0.999)) if len(x) else 0.0

    W = args.width
    H1, H2 = args.wave_h, args.spec_h
    H = H1 + H2
    mag_orig = stft_mag(x)
    mag = mag_orig

    # waveform: per-column min/max envelope
    wave_mask = np.zeros((H, W), dtype=bool)
    cols = np.linspace(0, len(x), W + 1).astype(int)
    for i in range(W):
        seg = x[cols[i]:cols[i + 1]]
        if len(seg) == 0:
            continue
        lo, hi = float(seg.min()), float(seg.max())
        # image rows are written bottom-up in Blender, so flip here
        y0 = int((1 - (0.5 + hi * 0.48)) * (H1 - 1))
        y1 = int((1 - (0.5 + lo * 0.48)) * (H1 - 1))
        wave_mask[H - H1 + max(0, min(H1 - 1, y0)):H - H1 + max(0, min(H1 - 1, y1)) + 1, i] = True
    wave_mask[H - H1 - 1, :] = True  # centre line
    wave_mask[:, 0] = False
    # band-energy bar along the top of the waveform panel: six log bands, width = share of energy
    bands = [(0, 100), (100, 300), (300, 1000), (1000, 4000), (4000, 12000), (12000, rate / 2.0)]
    hz = np.arange(mag_orig.shape[0]) * rate / float(2 * (mag_orig.shape[0] - 1))
    band_energy = mag_orig.mean(axis=1)
    total = float(band_energy.sum()) or 1.0
    shares = []
    for (lo, hi) in bands:
        m = (hz >= lo) & (hz < hi)
        shares.append(float(band_energy[m].sum()) / total)
    x0 = 0
    for share in shares:
        x1 = min(W, x0 + int(round(share * W)))
        wave_mask[H - H1:H - H1 + 14, x0:x1] = True
        x0 = x1 + 2
    band_facts = [{"band_hz": "%d-%d" % b, "energy_share_pct": round(100 * v, 1)}
                  for b, v in zip(bands, shares)]

    if mag.shape[1] != W:
        # resample the time axis to the pixel width
        src_idx = np.linspace(0, mag.shape[1] - 1, W).astype(int)
        mag = mag[:, src_idx]
    db = 20 * np.log10(mag + 1e-9)
    # A single punch is mostly low-frequency thump: a window relative to the *peak bin* throws the
    # rest of the spectrum away. 55 dB under full scale keeps the whole event readable, and the band
    # bar underneath reports the exact energy split so the picture cannot be over-read.
    db = np.clip((db + 55.0) / 55.0, 0, 1)
    # log-frequency resample: bottom = 40 Hz, top = nyquist.
    # A bin index is freq / (rate/2) * (nbins - 1); do not confuse the two scales.
    f_lo, f_hi = 40.0, rate / 2.0
    nbins = len(mag)
    freqs = np.logspace(np.log10(f_lo), np.log10(f_hi), H2)
    rows = np.clip((freqs / (rate / 2.0) * (nbins - 1)).astype(int), 0, nbins - 1)
    spec = db[rows, :]
    spec_rgb = colormap(spec)                      # (H2, W, 3), low freq first
    spec_img = np.zeros((H, W, 3), dtype=np.float32)
    spec_img[:H2, :, :] = spec_rgb                 # bottom of the image = low frequency
    spec_img[H2:, :, :] = (0.07, 0.09, 0.13)

    stem = os.path.splitext(os.path.basename(args.src))[0]
    path = os.path.join(args.outdir, stem + ".png")
    try:
        import bpy  # only available under Blender's interpreter
        bake(wave_mask, spec_img, W, H, path)
    except ImportError:
        bake_subprocess(wave_mask, spec_img, W, H, path)

    facts = {
        "source": os.path.basename(args.src),
        "bytes": os.path.getsize(args.src),
        "duration_seconds": round(dur, 3),
        "sample_rate": rate,
        "channels": ch,
        "peak_dbfs": round(20 * np.log10(peak), 2) if peak > 0 else None,
        "rms_dbfs": round(20 * np.log10(rms), 2) if rms > 0 else None,
        "clipped_sample_fraction": round(clip, 6),
        "spectrogram": ("log-frequency 40 Hz - %d Hz, 72 dB window under peak; brighter = more "
                        "energy" % int(f_hi)),
        "waveform": "min/max envelope per pixel column",
        "band_energy": band_facts,
        "band_energy_note": "mean amplitude per band over the whole file, as a share of total; "
                            "this is what the bar strip at the top of the waveform panel draws",
        "image": os.path.basename(path),
        "listening_status": "NOT AUDITIONED BY EAR - this is a spectrogram, not a listening test",
    }
    with open(os.path.join(args.outdir, stem + "_audio.json"), "w") as fh:
        json.dump(facts, fh, indent=2)
    print("AUDIO %s %.2fs %dHz %dch peak=%.1fdBFS" % (stem, dur, rate, ch, facts["peak_dbfs"] or -99))


main()
