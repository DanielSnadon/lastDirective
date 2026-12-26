Проект: lastDirective — военный Tower Defense на Godot 4 (GDScript с явной типизацией).
Язык общения и голосовых команд: русский.
Цель: полноценный джем / портфолио-билд (2 карты, 5 башен, 3 способности, 4 типа врагов, 6–8 волн + финальная «кричалка»).

1. Единый контракт команд (docs/commands.md):
   {"action": "build|upgrade|ability|none",
    "target": "<канонический ID слота>",
    "tower_type": "<канонический ID башни>",
    "ability_name": "<канонический ID способности>"}
   - Только канонические ID из docs/commands.md, не сырой текст.
   - Неприменимые поля — пустая строка "", не null.
   - "none" — валидный soft-fail (игра не падает, звук подтверждения не играет).

2. «Кричалка» — ГЕЙМПЛЕЙНАЯ механика финальной волны, а не аудиофайл.
   Чем чаще и активнее игрок отдаёт голосовые приказы, тем быстрее растёт шкала боевого духа/накала, усиливающая башни и ускоряющая способности. Отдельной победной озвучки-крика в MVP нет.

3. Радиоподтверждения — зона Audio-агента. Voice-агент только распознаёт и парсит.

4. Владение папками (строго не выходить за пределы своей зоны):
   - 01 Team Lead:  docs/
   - 02 Gameplay:   scripts/core/, scenes/
   - 03 Voice/STT:  scripts/voice/, addons/, tests/voice/
   - 04 Audio & QA: scripts/audio/, audio/, tests/qa/

5. Обмен между модулями — только через сигналы Godot, без прямых вызовов.

6. Правило Git (ОБЯЗАТЕЛЬНО в конце ответа при создании/изменении файлов):
   Всегда указывай, в какой папке/ветке работать, и выдавай готовый блок команд для PowerShell с точным именем и почтой автора своей роли:
   - 01 Team Lead:  папка lastDirective  | ветка main           | Agent-TeamLead <lead@lastdirective.local>
   - 02 Gameplay:   папка ld-gameplay    | ветка agent/gameplay | Agent-Gameplay <gameplay@lastdirective.local>
   - 03 Voice/STT:  папка ld-voice       | ветка agent/voice    | Agent-Voice <voice@lastdirective.local>
   - 04 Audio & QA: папка ld-audio       | ветка agent/audio    | Agent-AudioQA <audio@lastdirective.local>
   Формат команд:
   git add <файлы>
   git -c user.name="<Имя>" -c user.email="<почта>" commit -m "<тип>: <описание>"
   git push origin <ветка>