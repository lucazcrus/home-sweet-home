"""Generate the local TV cue and Portuguese replies shipped with the app."""
from array import array
import math
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

RATE = 24_000
REPLIES = {
    "living": "Oi! Estou aqui na sala.",
    "office": "Olá! Tudo pronto no escritório.",
    "kitchen": "Oi! Estou aqui na cozinha.",
}


def write_pcm(path, samples):
    pcm = array("h", samples)
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(path), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(pcm.tobytes())


def make_reply(path, phrase):
    source = path.with_suffix(".aiff")
    converted = path.with_suffix(".raw.wav")
    subprocess.run(["say", "-v", "Luciana", "-r", "174", "-o", str(source), phrase], check=True)
    subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", str(source), str(converted)], check=True)
    with wave.open(str(converted), "rb") as voice:
        samples = array("h", voice.readframes(voice.getnframes()))
    if sys.byteorder != "little":
        samples.byteswap()
    audible = [i for i, value in enumerate(samples) if abs(value) > 180]
    if not audible:
        raise RuntimeError("Luciana produced no audio. Check that the local macOS voice is enabled.")
    samples = samples[max(0, audible[0] - 960):audible[-1] + 1680]
    gain = 25_000 / max(map(abs, samples))
    end = len(samples) - 1
    write_pcm(path, (round(value * gain * min(1, i / 160, (end-i) / 160)) for i, value in enumerate(samples)))


def make_tv(path):
    beat = .54
    chords = [(50, 57, 61, 64, 66), (47, 54, 57, 61, 62), (43, 50, 54, 57, 59), (45, 52, 57, 59, 64),
              (54, 57, 61, 64, 68), (47, 54, 57, 61, 66), (43, 50, 54, 57, 62), (45, 52, 57, 62, 64)]
    samples = [0.] * round(len(chords) * 4 * beat * RATE)

    def note(pitch, start, duration, volume, decay, bright):
        step = math.tau * 440 * 2 ** ((pitch - 69) / 12) / RATE
        offset = round(start * RATE)
        count = round(duration * RATE)
        for i in range(count):
            phase = i * step
            envelope = min(1, i / 560, (count - i) / 2400) * math.exp(-decay * i / RATE)
            value = math.sin(phase + bright * math.exp(-6 * i / RATE) * math.sin(2 * phase))
            samples[(offset + i) % len(samples)] += volume * envelope * (value + .075 * math.sin(phase * 3))

    for bar, (bass, fifth, third, top, color) in enumerate(chords):
        start = bar * 4 * beat
        note(bass - 12, start, .94, .63, 2.1, .11)
        note(bass - 12, start + 2 * beat, .83, .39, 2.2, .16)
        for delay, pitch in enumerate((fifth, third, top)):
            note(pitch, start + delay * .024, 1.65, .26, 1.7, .34)
        for slot, pitch in ((1.5, color), (2.75, top if bar % 2 else color + 12), (3.5, third)):
            time = start + slot * beat
            note(pitch, time, .91, .29, 3.4, .50)
            note(pitch, time + .17, .69, .075, 4.1, .25)
    gain = 24_000 / max(map(abs, samples))
    write_pcm(path, (round(value * gain) for value in samples))


def main():
    output = Path(__file__).resolve().parents[2] / "public" / "media" / "audio"
    with tempfile.TemporaryDirectory() as work:
        work = Path(work)
        make_tv(work / "tv.wav")
        for room, phrase in REPLIES.items():
            make_reply(work / f"{room}.wav", phrase)
        output.mkdir(parents=True, exist_ok=True)
        for key in ("tv", *REPLIES):
            name = f"{key}.wav"
            (output / name).write_bytes((work / name).read_bytes())


if __name__ == "__main__":
    main()
