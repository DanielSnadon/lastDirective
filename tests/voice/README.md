# Проверка Voice

Из корня ld-voice запустить Godot 4 (тестировалось на 4.4.1)

    godot --headless --script tests/voice/run.gd

Ожидается Voice failures: 0 и код 0. Для тестов нужны docs/commands.md и скрипты, модель не нужна.

В главной сцене добавить Node Voice со скриптом scripts/voice/voice.gd. До публикации карты подключить map_changed к Voice._on_map_changed и battle_ended к Voice._on_battle_ended. Подписаться на command_parsed для речи и text_command_parsed для текста. Для финала подключить finale_phase_changed к Voice._on_finale_phase_changed, принять rally_called и last_directive_requested. command_received — ссылка типа Signal для GDScript на то же событие. В редакторе выбирать command_parsed. Обычный приказ даёт один словарь своего источника. Возгласы и последний приказ передаются отдельными сигналами без словаря. speech_activity отражает частоту валидных голосовых финалов с линейным спадом за 1,17–1,8 с. Таймеры и очки считает Gameplay.

Для микрофона установить [gdvosk](https://github.com/Nihlus/gdvosk/releases/tag/v1.0) под свою платформу в addons, включить Audio → Driver → Enable Input и разрешить запись в ОС. Скачать [русскую модель](https://alphacephei.com/vosk/models/vosk-model-small-ru-0.22.zip), заменить расширение zip на vosk без распаковки, сохранить в addons/vosk-model-small-ru-0.22.vosk. Перезапустить редактор. При экспорте включить *.vosk. Бинарники не входят в ветку.

Без зависимости или при отключённом вводе появляется строка со статусом. Для параллельной проверки с микрофоном включить show_text_input. Проверить на устройстве с разрешённым вводом, поскольку драйвер может показывать Default даже без сигнала.

1. На river произнести «Пулемёт на мост» дважды с паузой. Ожидать два build, без промежуточных событий.
2. Начать «Усиль», переключить на port и закончить «форт». Не должно быть upgrade. Затем отдельно произнести «Усиль форт» и получить один upgrade.
3. На port сказать «Залп на мост». Ожидать none. Проверить отсутствие мониторинга микрофона и спад активности до нуля.
