"""Render three original completion cues at build time using only the standard library."""
from math import exp, sin, cos, pi, sqrt
from pathlib import Path
from struct import pack
import sys
import wave

RATE = 32000
# Start (s), frequency, level, decay (s). Each voice has separate modal partials.
SCORES = {
    "Dew": (
        .76, .004, [(0, 587.33, .76, .090), (.093, 880, .92, .135),
                     (.099, 882.4, .16, .112), (.139, 1318.51, .16, .089)],
        [(1, 1, 1), (2.008, .14, .49), (3.98, .046, .27), (5.13, .017, .12)]),
    "Wood": (
        .46, .0018, [(0, 392, 1, .056), (.069, 493.88, .84, .067),
                      (.071, 246.94, .17, .060)],
        [(1, 1, 1), (2.02, .23, .58), (3.92, .22, .24), (6.17, .085, .11)]),
    "Orbit": (
        .91, .008, [(0, 440, .75, .147), (.073, 659.25, .66, .141),
                     (.165, 987.77, .59, .147), (.170, 1318.51, .13, .130)],
        [(1, 1, 1), (1.003, .32, .8), (2, .115, .53), (3.01, .047, .35)]),
}


def render(length, attack, notes, partials):
    out = [0.] * round(length * RATE)
    for onset, freq, amp, decay in notes:
        for i in range(round(onset * RATE), len(out)):
            t = i / RATE - onset
            if t < 0:
                continue
            # Gentle pitch settling at the strike and a raised-cosine attack.
            phase = 2 * pi * freq * (t + .00015 * (1 - exp(-t / .012)))
            envelope = .5 - .5 * cos(pi * min(1, t / attack))
            out[i] += amp * envelope * sum(level * sin(ratio * phase) * exp(-t / (decay * life))
                                           for ratio, level, life in partials)
    # A quiet early reflection rounds the sound without a long reverb tail.
    delay = round(.028 * RATE)
    for i in reversed(range(delay, len(out))):
        out[i] += .085 * out[i - delay]
        out[i] *= .5 - .5 * cos(pi * min(1, (len(out) - 1 - i) / (.055 * RATE)))
    gain = min(.43 / max(map(abs, out)), .082 / sqrt(sum(x*x for x in out) / len(out)))
    pcm = [round(x * gain * 32767) for x in out]
    assert pcm[0] == pcm[-1] == 0 and 3000 < max(map(abs, pcm)) < 15000
    return pack(f"<{len(pcm)}h", *pcm)


if __name__ == "__main__":
    dest = Path(sys.argv[1])
    dest.mkdir(parents=True, exist_ok=True)
    for name, score in SCORES.items():
        with wave.open(str(dest / (name + ".wav")), "wb") as audio:
            audio.setparams((1, 2, RATE, 0, "NONE", ""))
            audio.writeframes(render(*score))
