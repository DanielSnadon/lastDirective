#!/usr/bin/env python3
"""Local streaming T-one worker. Same bounded PCM16/stdout protocol as Vosk.

Only endpointed transcripts leave the recognizer. An epoch change discards
all decoder state; a partial result is never a playable game command.
"""
from array import array
import json
import os
from pathlib import Path
import struct
import sys

# The portable Windows pack contains the native sherpa/ORT dependencies.
_dll_dir = None
if os.name == 'nt':
    lib = Path(sys.executable).resolve().parent / 'sherpa_onnx' / 'lib'
    if lib.is_dir():
        _dll_dir = os.add_dll_directory(str(lib))
import sherpa_onnx  # noqa: E402

MAX_BYTES = 262144


def make_recognizer(model: Path):
    # The pretrained T-one expects 8 kHz, but sherpa resamples our actual
    # capture rate itself. CPU only, two threads, no language/network API.
    return sherpa_onnx.OnlineRecognizer.from_t_one_ctc(
        model=str(model / 'model.onnx'), tokens=str(model / 'tokens.txt'),
        num_threads=2, sample_rate=8000, provider='cpu',
        enable_endpoint_detection=True, rule1_min_trailing_silence=2.4,
        rule2_min_trailing_silence=1.2, rule3_min_utterance_length=20.0,
    )


def read_exact(source, n: int):
    out = bytearray()
    while len(out) < n:
        part = source.read(n - len(out))
        if not part:
            return None
        out.extend(part)
    return bytes(out)


def send(out, line: str = ''):
    out.write((line + '\n').encode('utf-8'))
    out.flush()


def serve(model: Path, rate: int, source, out):
    if not 8000 <= rate <= 192000:
        raise ValueError('unsupported capture rate')
    # Resolve the game's local directory with Python's Unicode-aware path
    # API, then use ASCII relative filenames through native ONNX. This
    # avoids a model path failing on Windows profiles named in Cyrillic.
    os.chdir(model.resolve())
    recognizer = make_recognizer(Path('.'))
    stream = None
    epoch = None
    send(out, 'ready')
    while True:
        data = read_exact(source, 4)
        if data is None:
            return
        size, = struct.unpack('<I', data)
        if not size:
            return
        if size > MAX_BYTES or size % 2:
            raise ValueError('invalid PCM size')
        next_epoch = read_exact(source, 4)
        if next_epoch is None:
            return
        next_epoch, = struct.unpack('<I', next_epoch)
        pcm = read_exact(source, size)
        if pcm is None:
            return
        if stream is None or next_epoch != epoch:
            # Recreate, not reset, at a discontinuity: both encoder and
            # decoder context from the previous generation are invalid.
            stream = recognizer.create_stream()
            stream.accept_waveform(rate, [0.0] * int(rate * 0.3))
            epoch = next_epoch
        samples = array('h', pcm)
        if sys.byteorder != 'little':
            samples.byteswap()
        stream.accept_waveform(rate, [sample / 32768.0 for sample in samples])
        while recognizer.is_ready(stream):
            recognizer.decode_stream(stream)
        if recognizer.is_endpoint(stream):
            text = recognizer.get_result(stream)
            recognizer.reset(stream)
            # JSON escaping avoids extra lines; one response per block.
            send(out, json.dumps({'text': text}, ensure_ascii=False) if text else '')
        else:
            send(out)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('usage: worker.py MODEL_DIRECTORY CAPTURE_RATE')
    serve(Path(sys.argv[1]), int(sys.argv[2]), sys.stdin.buffer, sys.stdout.buffer)
