#!/usr/bin/env python3
"""Optional synthetic speech QA corpus; no microphone, no model download.
Requires piper-tts, FFmpeg and a locally acquired Russian Piper ONNX voice.
These are fictional video-game UI phrases. Do not treat this sample as a
measurement of a real player's microphone or general STT accuracy.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import wave

PHRASES = (
    'клетка шесть дэ', 'клетка дэ шесть', 'клетка эм девять',
    'выбери эн восемь', 'позиция оу четыре', 'клетка пи семь',
    'клетка джи три', 'клетка эль шесть', 'позиция ай два',
    'пулемёт на дэ шесть', 'поставь радар на бэ два',
    'поставь зенитку на дэ шесть', 'покажи карту противника',
    'начать волну', 'усиль шесть дэ', 'не выбирай дэ шесть',
    'клетка птицы стоит на столе', 'сегодня хорошая погода',
    'клетка шесть лишних', 'клетка дэ шесть, потом покажи мою карту',
    'клетка си три', 'клетка семь пи', 'клетка четыре эйч',
    'выбери позицию дэ шесть', 'добрый вечер, как дела',
    'клетка дэ шесть или бэ два', 'пожалуйста, выбери клетку шесть дэ',
    'давай начнём разговор про погоду',
)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists() and any(args.out.iterdir()):
        parser.error('--out must be a new or empty directory')
    from piper import PiperVoice, SynthesisConfig
    args.out.mkdir(parents=True, exist_ok=True)
    voice = PiperVoice.load(args.model)
    manifest = []
    with tempfile.TemporaryDirectory() as work:
        raw_path = Path(work) / 'raw.wav'
        for i, phrase in enumerate(PHRASES, 1):
            for speed in (1.0, 0.87):
                file = f'{i:02d}-{speed}.wav'
                with wave.open(str(raw_path), 'wb') as wav:
                    voice.synthesize_wav(phrase, wav, syn_config=SynthesisConfig(length_scale=speed))
                subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
                                '-i', str(raw_path), '-af', 'apad=pad_dur=1.5',
                                '-ar', '16000', '-ac', '1', '-c:a', 'pcm_s16le',
                                str(args.out / file)], check=True)
                manifest.append({'file': file, 'phrase': phrase, 'length_scale': speed,
                                 'synthetic': f'Piper {args.model.stem}'})
    (args.out / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2),
                                            encoding='utf-8')
    print(f'{len(manifest)} synthetic clips (16 kHz, mono)')


if __name__ == '__main__':
    main()
