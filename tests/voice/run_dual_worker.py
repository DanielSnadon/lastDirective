#!/usr/bin/env python3
"""Replay local mono PCM16 WAV clips through the shipped dual-decoder protocol.

Manifest is JSON [{file, phrase, ...}], where file names are relative to the
manifest. This code never records audio or downloads model files. On Linux,
compile the same C source and set LD_LIBRARY_PATH to a local Vosk library.
"""
import argparse
import json
from pathlib import Path
import struct
import subprocess
import wave


def run(worker, model, grammar, manifest, output):
    samples = json.loads(manifest.read_text(encoding="utf-8"))
    results = []
    process = subprocess.Popen(
        [str(worker.resolve()), str(model.resolve()), "16000", str(grammar.resolve())],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
    )
    try:
        if process.stdout.readline().strip() != b"ready":
            raise RuntimeError("Worker failed to initialize")
        for epoch, sample in enumerate(samples, 1):
            with wave.open(str(manifest.parent / sample["file"]), "rb") as wav:
                if wav.getparams()[:3] != (1, 2, 16000):
                    raise ValueError(f"{sample['file']}: expected mono PCM16 16000 Hz")
                pcm = wav.readframes(wav.getnframes())
            endpoints = []
            for start in range(0, len(pcm), 3200):
                chunk = pcm[start:start + 3200]
                process.stdin.write(struct.pack("<II", len(chunk), epoch) + chunk)
                process.stdin.flush()
                line = process.stdout.readline()
                if not line:
                    raise RuntimeError(f"Worker stopped on {sample['file']}")
                if line.strip():
                    event = json.loads(line)
                    if not isinstance(event.get("free"), dict) or not isinstance(event.get("grammar"), dict):
                        raise ValueError("Malformed paired hypotheses")
                    endpoints.append(event)
            results.append({**sample, "endpoints": endpoints})
            print(sample["file"], [(r["free"].get("text"), r["grammar"].get("text")) for r in endpoints])
        process.stdin.write(bytes(4))
        process.stdin.flush()
        if process.wait(timeout=10):
            raise RuntimeError("Worker exited unsuccessfully")
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
    output.write_text(json.dumps(results, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("worker", "model", "grammar", "manifest", "output"):
        parser.add_argument(name, type=Path)
    run(**vars(parser.parse_args()))
