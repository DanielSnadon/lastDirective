#!/usr/bin/env python3
"""Optional acoustic smoke test: feed the real worker WAV, never a microphone.

Usage: PYTHONPATH=<sherpa installed> python tests/voice/tone_worker_protocol.py \
  --model MODEL_DIR --wav sample.wav --expect 'a substring of the result'
The WAV must be uncompressed mono PCM16. No network or audio recording.
"""
from pathlib import Path
import argparse
import json
import struct
import subprocess
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--model', type=Path, required=True)
    p.add_argument('--wav', type=Path, required=True)
    p.add_argument('--expect', default='')
    p.add_argument('--quiet', action='store_true', help='Expect no text in silence fixture')
    args = p.parse_args()
    with wave.open(str(args.wav), 'rb') as wav:
        assert wav.getnchannels() == 1 and wav.getsampwidth() == 2 and wav.getcomptype() == 'NONE'
        rate, samples = wav.getframerate(), wav.readframes(wav.getnframes())
    # First a short discarded epoch; a new generation must not inherit
    # any of its pending recognizer state. Feed actual 100 ms PCM chunks.
    wire = bytearray()
    requests = 0

    def enqueue(data, epoch):
        nonlocal requests
        block = int(rate / 10) * 2
        for i in range(0, len(data), block):
            segment = data[i:i+block]
            wire.extend(struct.pack('<II', len(segment), epoch))
            wire.extend(segment)
            requests += 1

    enqueue(b'\x00' * rate, 1)
    enqueue(samples + b'\x00' * rate * 6, 2)
    wire.extend(struct.pack('<I', 0))
    proc = subprocess.run([sys.executable, '-u', str(ROOT/'addons/voice_tone/worker.py'), str(args.model), str(rate)], input=wire, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60, check=True)
    lines = proc.stdout.decode('utf-8').splitlines()
    assert lines[0] == 'ready', lines[:2]
    assert len(lines) == requests + 1, (len(lines), requests, proc.stderr.decode(errors='replace'))
    texts = [json.loads(line)['text'] for line in lines[1:] if line]
    result = ' '.join(texts)
    if args.quiet:
        assert not result, result
    elif args.expect:
        assert args.expect.casefold().replace('ё','е') in result.casefold().replace('ё','е'), result
    else:
        assert result, 'No endpointed speech detected'
    print(f'{args.wav.name} ({rate} Hz, {requests} blocks): {result or "[silence]"}')


if __name__ == '__main__':
    main()
