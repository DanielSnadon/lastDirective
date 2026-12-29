#!/usr/bin/env python3
"""Render Last Directive's original Russian game voice lines with a local Piper model.

Usage: python tools/generate_announcer.py --model path/to/ru_RU-denis-medium.onnx
Requires piper-tts>=1.5, ffmpeg. Model weights stay outside the repository.
Optional --formations JSON array of strings creates full formation clips as well.
Use --only-context to render only the short new story/training/encouragement clips.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1]
# In-game terms only; the presenter never utters executable command phrases.
TYPES = {
    'I': 'пехота', 'B': 'бронетранспортёры', 'D': 'дроны', 'T': 'танки',
    'S': 'разведчики', 'H': 'тяжёлые отряды', 'C': 'Призраки',
    'V': 'Щиты', 'R': 'Искры', 'M': 'Мотыльки', 'X': 'Колосс',
}
MAPS = {
    'river': 'Переправа. Держим связь.', 'port': 'Порт. Канал связи открыт.',
    'canyon': 'Каньон. Все посты на связи.', 'tundra': 'Тундра. Связь устойчива.',
    'marsh': 'Болота. Доклад принят.', 'forest': 'Чаща. Мы на связи.',
    'station': 'Станция. Дежурная смена на связи.', 'quarry': 'Карьер. Сектор на связи.',
    'islands': 'Острова. Канал открыт.', 'ridge': 'Хребет. Связь установлена.',
}
REPLIES = {
    'mg_nest': ('Пулемёт готов.', 'Позиция занята.'),
    'mortar': ('Миномёт готов.', 'Расчёт на месте.'),
    'aa_gun': ('Зенитка готова.', 'Связь с расчётом.'),
    'at_gun': ('Пушка готова.', 'Позиция отмечена.'),
    'radar_tower': ('Радар включён.', 'Обзор подтверждён.'),
    'tesla': ('Тесла на связи.', 'Катушка готова.'),
    'sniper': ('Снайпер на связи.', 'Пост подготовлен.'),
    'upgrade': ('Усиление готово.', 'Позиция улучшена.'),
    'airstrike': ('Принято.', 'Приказ выполнен.'),
    'artillery': ('Есть подтверждение.', 'Доклад получен.'),
    'emp_flare': ('Импульс прошёл.', 'Разряд завершён.'),
}
DISPATCH = {
    'brief_river': 'Переправа. Первая сводка.', 'brief_port': 'Порт. Первая сводка.',
    'brief_2': 'Вторая волна. Пехота и транспорт.',
    'brief_3': 'Третья волна. Пехота, дроны и транспорт.',
    'brief_4': 'Четвёртая волна. Группа в движении.',
    'brief_5': 'Пятая волна. Замечены танки.',
    'brief_6': 'Шестая волна. Дроны и транспорт.',
    'brief_7': 'Седьмая волна. Подходит новая группа.',
    'brief_8': 'Последняя сводка. Связь открыта.',
    'urgent_airstrike': 'Есть.', 'urgent_artillery': 'Принято.', 'urgent_emp_flare': 'Разряд.',
    'last_stand': 'Канал перегружен. Мы вас слышим.',
    'last_directive': 'Экипаж на связи. Ждём решения.',
    'victory': 'Сектор удержан. Задание выполнено.',
    'defeat': 'Канал связи потерян.',
}


# Friendly, concise game commentary; no command or trigger phrases.
CONTEXT = {
    'progress_1': 'Хорошая работа.',
    'progress_2': 'Ещё один этап позади.',
    'progress_3': 'Есть время перевести дух.',
    'progress_4': 'Мы на связи. Всё идёт по плану.',
    'story_intro': 'Новая глава истории. Запись открыта.',
    'training_intro': 'Это учебный полигон. Здесь можно пробовать без спешки.',
    'training_done': 'Зачёт получен. Хорошая работа!',
    'boss': 'Особый этап. Вся команда рядом.',
    'final': 'Связь с командой сохранена. Последний этап.',
    'story_victory': 'Задание выполнено. Новая запись в архиве.',
    'retry': 'Этот этап остаётся доступным. Можно попытаться снова.',
}


def formation(codes: str) -> str:
    labels = [TYPES[k] for k in sorted(set(codes)) if k in TYPES and k != 'X']
    if not labels:
        return 'На подходе Колосс.' if 'X' in codes else 'На подходе новая группа.'
    if len(labels) > 1:
        line = ', '.join(labels[:-1]) + ' и ' + labels[-1]
    else:
        line = labels[0]
    return ('Внимание. Колосс и ' if 'X' in codes else 'На подходе ') + line + '.'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', type=Path, required=True)
    parser.add_argument('--formations', type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--only-formations', action='store_true')
    mode.add_argument('--only-context', action='store_true')
    args = parser.parse_args()
    from piper_tts import PiperVoice, SynthesisConfig
    voice = PiperVoice.load(args.model)
    lines = {}
    if not args.only_formations:
        lines.update({f'audio/announcer/context_{k}.ogg': t for k, t in CONTEXT.items()})
    if not args.only_formations and not args.only_context:
        lines.update({f'audio/announcer/map_{k}.ogg': t for k, t in MAPS.items()})
        lines.update({f'audio/announcer/enemy_{k.lower()}.ogg': v.capitalize() + '.' for k, v in TYPES.items()})
        lines.update({'audio/announcer/incoming.ogg': 'Сводка. На подходе:',
                      'audio/announcer/cleared.ogg': 'Сектор чист. Подготовка.',
                      'audio/announcer/test.ogg': 'Штаб на связи. Проверка громкости.'})
        lines.update({f'audio/radio/{k}_{suffix}.ogg': t for k, pair in REPLIES.items() for suffix, t in zip('ab', pair)})
        lines.update({f'audio/dispatch/{k}.ogg': t for k, t in DISPATCH.items()})
        lines.update({'audio/river/brief_river.ogg': MAPS['river'],
                      'audio/river/mg_nest_a.ogg': REPLIES['mg_nest'][0],
                      'audio/river/victory.ogg': DISPATCH['victory']})
    forms = ['I', 'IB', 'IBD', 'IBDT', 'BDHIST', 'BCDHIST']
    if args.formations:
        forms.extend(json.loads(args.formations.read_text(encoding='utf-8')))
    if not args.only_context:
        for key in sorted({''.join(sorted(set(x))) for x in forms}):
            lines[f'audio/announcer/formation_{key.lower()}.ogg'] = formation(key)
    for rel, text in lines.items():
        output = ROOT / rel
        output.parent.mkdir(parents=True, exist_ok=True)
        short = '/radio/' in rel or 'mg_nest_a' in rel or 'urgent_' in rel
        cfg = SynthesisConfig(length_scale=0.82 if short else 0.94,
                              noise_scale=0.52, noise_w_scale=0.36, sentence_silence=0.08)
        with tempfile.TemporaryDirectory() as td:
            raw = Path(td)/'line.wav'
            with wave.open(str(raw), 'wb') as wav:
                voice.synthesize_wav(text, wav, syn_config=cfg)
            # Subtle lower register, a clean close-mic texture. The Godot Radio bus
            # applies the narrower band-pass separately for in-game dispatch.
            subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-i', str(raw),
                            '-af', 'asetrate=20948,aresample=24000,atempo=1.05,highpass=f=78,lowpass=f=7600,'
                            'acompressor=threshold=0.13:ratio=2.2:attack=10:release=90,'
                            'alimiter=limit=0.84,afade=t=in:d=0.012',
                            '-c:a', 'libvorbis', '-q:a', '3', '-ac', '1', str(output)], check=True)
        print(rel, ':', text, flush=True)


if __name__ == '__main__':
    main()
