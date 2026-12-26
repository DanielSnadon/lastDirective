# Локальный Vosk для Windows x64

Godot 4.4.1 запускает voice.exe через стандартные потоки только после подтверждения F3 или в отдельном тесте WAV. Модель и библиотеки проверяются SHA-256 и автоматически извлекаются в user://voice-045. Ошибка оставляет текст и мышь. Для повторной попытки нажать F3. Python, сеть и ключи не требуются. Кэш содержит файлы движка и модели. Аудио в кэш не записывается.

* [Vosk API 0.3.45](https://pypi.org/project/vosk/0.3.45/#files), win_amd64 wheel, SHA-256 6994ddc68556c7e5730c3b6f6bad13320e3519b13ce3ed2aa25a86724e7c10ac. В runtime.zip включены четыре неизменённые DLL из vosk/. Исходники [Vosk](https://github.com/alphacep/vosk-api), [GCC](https://gcc.gnu.org/releases.html) и [winpthreads](https://github.com/mingw-w64/mingw-w64/tree/master/mingw-w64-libraries/winpthreads). Лицензии в этом каталоге.
* [vosk-model-small-ru-0.22](https://alphacephei.com/vosk/models), Apache 2.0. Неизменённый ZIP с расширением vosk из [зеркала](https://huggingface.co/rhasspy/vosk-models/blob/8e5f85a35b402c35022b5af62c101dd6a06d0219/ru/vosk-model-small-ru-0.22.zip). Хеши обеих поставок в scripts/voice/local_vosk.gd.
* voice.exe собирается из scripts/voice/worker.c. В MSYS2 UCRT64 из корня проекта после извлечения DLL в каталог сборки выполнить gcc -municode -O2 -s scripts/voice/worker.c build/libvosk.dll -o build/voice.exe. Упаковать четыре DLL и EXE без родительского каталога и обновить RUNTIME_HASH.

Поток stdin содержит длину блока в байтах (uint32 LE), номер поколения (uint32 LE) и моно PCM16 LE. Смена поколения пересоздаёт распознаватель. Длина 0 завершает процесс. stdout возвращает ready, затем по одной строке на блок, пустой до окончательной гипотезы.
