"""Cut the ElevenLabs sound sheet into the game's files.

  python3 scripts/split-elevenlabs-sounds.py tengri-sesler.mp3      -> godot/audio/*.mp3 and music.ogg

The sheet is one file so that only one download is needed: every effect starts at a known second
(SLOTS), already trimmed and levelled, with silence after it; the music loop comes last.
ElevenLabs flow: HjmeME5Aa2sX4cuo5839 (prompts and other takes are there). Needs ffmpeg and numpy.
"""
import os
import subprocess
import sys

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'godot', 'audio')
SLOT = 6.0  # seconds from one effect to the next
NAMES = ['anchor', 'arrow1', 'arrow2', 'build', 'camel', 'cannon', 'capture', 'catapult', 'click', 'defeat',
         'elephant', 'elephant_move', 'horse', 'horse_move', 'levelup', 'musket', 'naval', 'raid', 'research',
         'ship_move', 'step', 'sword1', 'sword2', 'train', 'turn', 'victory']
MUSIC_AT = SLOT * len(NAMES)


def read(path):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-f', 'f32le', '-ac', '2', '-ar', str(SR), '-'],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()


def write(name, a, args):
    ch = 1 if a.ndim == 1 else a.shape[1]
    subprocess.run(['ffmpeg', '-y', '-v', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', str(ch), '-i', '-', *args,
                    os.path.join(OUT, name)], input=a.astype(np.float32).tobytes(), check=True)


def main():
    a = read(sys.argv[1])
    if len(a) < (MUSIC_AT + 30) * SR:
        sys.exit('the sheet is too short: %.1f s' % (len(a) / SR))
    for i, n in enumerate(NAMES):
        s = a[int(i * SLOT * SR):int((i * SLOT + 5.5) * SR)].mean(axis=1)
        loud = np.nonzero(np.abs(s) > 0.002)[0]
        if len(loud) == 0:
            sys.exit('nothing in the slot of ' + n)
        s = s[max(0, loud[0] - 64):loud[-1] + 64]
        write(n + '.mp3', s, ['-b:a', '96k'])
        print('%-14s %.2f s  peak %.2f' % (n, len(s) / SR, np.abs(s).max()))
    m = a[int(MUSIC_AT * SR):]
    # the loop's own edges are cuts in full sound: find them, then join end and start without a step
    loud = np.nonzero(np.abs(m).max(axis=1) > 0.05)[0]
    m = m[loud[0]:loud[-1] + 1]
    k = int(0.02 * SR)
    fade = np.linspace(0, 1, k)[:, None]
    m = np.concatenate([m[-k:] * (1 - fade) + m[:k] * fade, m[k:-k]])
    write('music.ogg', m, ['-c:a', 'libvorbis', '-q:a', '2'])
    print('music          %.2f s' % (len(m) / SR))


if __name__ == '__main__':
    main()
