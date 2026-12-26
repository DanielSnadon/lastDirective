# 04 · Audio & QA

Общие условия — Godot 4, GDScript с явными типами, между модулями только сигналы. См. [контракт](../commands.md), [баланс](../game_design.md) и [радио](../radio_lines.md). Сигналы подключает 02 в главной сцене до первой публикации карты.

ld-audio / agent/audio · scripts/audio/, audio/, tests/qa/

## Вход

Сигнал command_executed(command: Dictionary) от Gameplay и таблица реплик. Для очистки очереди при завершении боя использовать сигнал battle_ended() от Gameplay.

## Выход

Узел Radio (scripts/audio/radio.gd), 16 клипов для восьми ключей в audio/radio/ с именами <ключ>_a.ogg и <ключ>_b.ogg, очередь по правилам радио.

Первый этап завершён. [Текущая задача без тестов](04_audio_qa_02.md).
