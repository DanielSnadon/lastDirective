"""Fake local worker for IPC regression tests; never records any microphone."""
import json
import struct
import sys
import time

mode = sys.argv[1]
if mode == "fail":
    sys.exit(7)
if mode == "hang":
    time.sleep(120)
    sys.exit(8)
print("ready", flush=True)
blocks = 0
while True:
    header = sys.stdin.buffer.read(4)
    if len(header) != 4:
        break
    size, = struct.unpack("<I", header)
    if size == 0:
        break
    epoch_raw = sys.stdin.buffer.read(4)
    if len(epoch_raw) != 4:
        break
    epoch, = struct.unpack("<I", epoch_raw)
    if len(sys.stdin.buffer.read(size)) != size:
        break
    if mode == "probe_fail" and blocks == 0:
        sys.exit(9)
    blocks += 1
    if epoch == 0x7fffffff:
        # This is synthetic startup silence, never emit a transcript.
        print("", flush=True)
        continue
    if mode == "malformed":
        print("{broken JSON", flush=True)
    elif mode == "dual":
        print(json.dumps({"free":{"text":"test"},"grammar":{"text":"test"}}), flush=True)
    elif mode == "classic" or mode == "tone":
        print(json.dumps({"text":"test"}), flush=True)
