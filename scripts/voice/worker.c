#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <fcntl.h>
#include <io.h>

extern void vosk_set_log_level(int);
extern void *vosk_model_new(const char *);
extern void vosk_model_free(void *);
extern void *vosk_recognizer_new(void *, float);
extern void vosk_recognizer_free(void *);
extern int vosk_recognizer_accept_waveform(void *, const char *, int);
extern const char *vosk_recognizer_result(void *);

// One length-prefixed PCM16 request, one line of JSON. Zero length closes.
int wmain(int argc, wchar_t **argv) {
    if (argc != 3 || !SetCurrentDirectoryW(argv[1])) return 1;
    _setmode(_fileno(stdin), _O_BINARY);
    setvbuf(stdout, NULL, _IONBF, 0);
    vosk_set_log_level(-1);
    void *model = vosk_model_new(".");
    if (!model) return 2;
    float rate = (float)_wtoi(argv[2]);
    void *rec = NULL;
    uint32_t generation = 0, size, next;
    static char pcm[262144];
    puts("ready");
    while (fread(&size, 4, 1, stdin) == 1 && size) {
        if (size > sizeof pcm || size % 2 || !fread(&next, 4, 1, stdin)
            || fread(pcm, 1, size, stdin) != size) break;
        if (!rec || generation != next) {
            if (rec) vosk_recognizer_free(rec);
            rec = vosk_recognizer_new(model, rate);
            generation = next;
            if (!rec) break;
        }
        int status = vosk_recognizer_accept_waveform(rec, pcm, size);
        if (status < 0) break;
        if (status) {
            const char *p = vosk_recognizer_result(rec);
            for (; *p; ++p) if (*p != '\n' && *p != '\r') putchar(*p);
        }
        puts("");
    }
    if (rec) vosk_recognizer_free(rec);
    vosk_model_free(model);
    return 0;
}
