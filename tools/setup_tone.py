#!/usr/bin/env python3
"""Explicitly build the optional, portable Windows-x64 T-one offline pack.

Nothing is fetched during game startup. The generated deterministic pack is
ignored by Git because the model alone exceeds GitHub's regular file limit.
"""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path, PurePosixPath
import shutil
import tarfile
import tempfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MODEL = 'sherpa-onnx-streaming-t-one-russian-2025-09-08'
ARTIFACTS = {
    'tone.tar.bz2': ('https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/' + MODEL + '.tar.bz2', 'b9c907450e99a6e5049e279bf18368a17db0bdc5e63b7fa978943138debbe3ae'),
    'python-3.12.10-embed-amd64.zip': ('https://www.python.org/ftp/python/3.12.10/python-3.12.10-embed-amd64.zip', '4acbed6dd1c744b0376e3b1cf57ce906f9dc9e95e68824584c8099a63025a3c3'),
    'sherpa_win.whl': ('https://files.pythonhosted.org/packages/3a/a0/496e2d83b04c884fe992bcccce93fc586b11769de85df724111fac96cfec/sherpa_onnx-2.0.4-cp312-cp312-win_amd64.whl', 'ede4c032ce527c953138c226e91228ed987c790987b7ac8c11b37da37ef66779'),
    'sherpa_core_win.whl': ('https://files.pythonhosted.org/packages/17/1c/c257f40d17c228c627961f7d65fbb2aa4397c7393cb6779b99eeb32f9947/sherpa_onnx_core-2.0.4-py3-none-win_amd64.whl', 'c4ae7a06bedc35b52f1278c2dbddd5d33758ae0573a11357bcf87577c8502574'),
    'onnxruntime-LICENSE': ('https://raw.githubusercontent.com/microsoft/onnxruntime/v1.28.2/LICENSE', '2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c'),
    'onnxruntime-ThirdPartyNotices.txt': ('https://raw.githubusercontent.com/microsoft/onnxruntime/v1.28.2/ThirdPartyNotices.txt', '0e07b95f3a8d6230037707c5c4a2b554d12c4cb67369669ac255635528ffcee2'),
}
PACK_SHA256 = "b6202f0914357c78f94e1227a34d70141c760f2ac3eda9f20a6994ebd7ea9321"


def digest(path: Path) -> str:
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def acquire(cache: Path, name: str) -> Path:
    url, expected = ARTIFACTS[name]
    path = cache / name
    if path.is_file() and digest(path) == expected:
        print(f'Verified cache {name}', flush=True)
        return path
    temp = path.with_suffix(path.suffix + '.part')
    print(f'Downloading {name}', flush=True)
    try:
        req = urllib.request.Request(url, headers={'User-Agent': 'LastDirective-tone-pack/1'})
        with urllib.request.urlopen(req, timeout=120) as source, temp.open('wb') as out:
            shutil.copyfileobj(source, out, length=1024 * 1024)
        if digest(temp) != expected:
            raise ValueError(f'SHA-256 mismatch: {name}')
        temp.replace(path)
        return path
    finally:
        temp.unlink(missing_ok=True)


def safe_name(name: str) -> PurePosixPath:
    path = PurePosixPath(name)
    if path.is_absolute() or '..' in path.parts or '\\' in name or ':' in name or not path.parts:
        raise ValueError(f'Unsafe archive name: {name!r}')
    return path


def extract_zip(source: Path, stage: Path, include):
    with zipfile.ZipFile(source) as archive:
        for entry in archive.infolist():
            if entry.is_dir() or not include(entry.filename):
                continue
            dest = stage.joinpath(*safe_name(entry.filename).parts)
            dest.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(entry) as src, dest.open('wb') as out:
                shutil.copyfileobj(src, out, length=1024 * 1024)


def extract_model(source: Path, stage: Path):
    dest = stage / 'model'
    dest.mkdir()
    with tarfile.open(source, 'r:bz2') as archive:
        # Do not unpack examples, links or unrelated archive members.
        for name in ('model.onnx', 'tokens.txt', 'LICENSE', 'README.md'):
            member = archive.getmember(f'{MODEL}/{name}')
            if not member.isfile():
                raise ValueError(f'Model file not regular: {name}')
            with archive.extractfile(member) as src, (dest / name).open('wb') as out:
                shutil.copyfileobj(src, out, length=1024 * 1024)


def build(cache: Path, output: Path):
    cache.mkdir(parents=True, exist_ok=True)
    files = {name: acquire(cache, name) for name in ARTIFACTS}
    output.parent.mkdir(parents=True, exist_ok=True)
    temp = output.with_suffix('.partial.zip')
    try:
        with tempfile.TemporaryDirectory(prefix='tone-build-') as td:
            stage = Path(td)
            extract_zip(files['python-3.12.10-embed-amd64.zip'], stage, lambda _: True)
            for name in ('sherpa_win.whl', 'sherpa_core_win.whl'):
                # Runtime modules and original licensing/metadata; no unused
                # C++ headers, linker libraries or duplicate Scripts DLLs.
                extract_zip(files[name], stage, lambda p: (p.startswith('sherpa_onnx/') and not p.startswith('sherpa_onnx/include/') and not p.endswith('.lib')) or '.dist-info/' in p)
            extract_model(files['tone.tar.bz2'], stage)
            for name in ('onnxruntime-LICENSE', 'onnxruntime-ThirdPartyNotices.txt'):
                shutil.copyfile(files[name], stage / name)
            assert (stage/'python.exe').is_file() and (stage/'sherpa_onnx/lib/_sherpa_onnx.cp312-win_amd64.pyd').is_file()
            # Store files uncompressed and in fixed order/metadata for identical
            # pack SHA-256 across Python/zlib versions and operating systems.
            with zipfile.ZipFile(temp, 'w', compression=zipfile.ZIP_STORED) as archive:
                for path in sorted(stage.rglob('*'), key=lambda p: p.relative_to(stage).as_posix()):
                    if not path.is_file():
                        continue
                    info = zipfile.ZipInfo(path.relative_to(stage).as_posix(), (2025, 1, 1, 0, 0, 0))
                    info.create_system = 0
                    info.external_attr = 0x20
                    info.file_size = path.stat().st_size
                    with path.open('rb') as src, archive.open(info, 'w') as dst:
                        shutil.copyfileobj(src, dst, length=1024 * 1024)
        sha = digest(temp)
        if PACK_SHA256 and sha != PACK_SHA256:
            raise ValueError(f'Unexpected generated pack SHA-256: {sha}')
        temp.replace(output)
        print(f'Pack: {output}\nBytes: {output.stat().st_size}\nSHA-256: {sha}')
    finally:
        temp.unlink(missing_ok=True)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--cache', type=Path, help='Reuse this folder for verified original archives')
    cli.add_argument('--output', type=Path, default=ROOT/'addons/voice_tone/pack.zip')
    args = cli.parse_args()
    if args.cache:
        build(args.cache, args.output)
    else:
        with tempfile.TemporaryDirectory(prefix='tone-cache-') as td:
            build(Path(td), args.output)


if __name__ == '__main__':
    main()
