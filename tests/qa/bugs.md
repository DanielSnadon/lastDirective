[agent/audio] Устаревший сценарий radio_test.gd (по коду, без запуска) → после _on_battle_ended сразу вызвать _on_command_executed → для нового боя нужен _on_map_changed / сценарий ждёт ответ в уже завершённом бою.
[agent/audio] Исправлено в 99f1388 → после battle_ended повторить приказ до и после map_changed("river") → тишина до смены карты, затем вариант A / PASS radio, Godot 4.4.1.
