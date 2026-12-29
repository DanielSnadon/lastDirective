/* Offline two-decoder speech worker, no network or audio storage.
 * Windows uses the unchanged DLLs from the verified bundled runtime.
 * Linux build is only for the synthetic-audio regression test.
 */
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#include <fcntl.h>
#include <io.h>
typedef HMODULE Library;
#define SYMBOL(lib, name) ((void *)GetProcAddress(lib, name))
#else
#include <dlfcn.h>
#include <unistd.h>
typedef void *Library;
#define SYMBOL(lib, name) dlsym(lib, name)
#endif

static void (*log_level)(int);
static void *(*model_new)(const char *);
static void (*model_free)(void *);
static void *(*rec_new)(void *, float);
static void *(*grammar_new)(void *, float, const char *);
static void (*rec_free)(void *);
static int (*rec_accept)(void *, const char *, int);
static const char *(*result)(void *);
static const char *(*final_result)(void *);
static void (*set_words)(void *, int);

static int load_api(void) {
#ifdef _WIN32
    Library lib = LoadLibraryW(L"libvosk.dll");
#else
    Library lib = dlopen("libvosk.so", RTLD_NOW);
#endif
    if (!lib) return 0;
#define LOAD(fn, name) do { *(void **)(&fn) = SYMBOL(lib, name); if (!fn) return 0; } while (0)
    LOAD(log_level, "vosk_set_log_level");
    LOAD(model_new, "vosk_model_new");
    LOAD(model_free, "vosk_model_free");
    LOAD(rec_new, "vosk_recognizer_new");
    LOAD(grammar_new, "vosk_recognizer_new_grm");
    LOAD(rec_free, "vosk_recognizer_free");
    LOAD(rec_accept, "vosk_recognizer_accept_waveform");
    LOAD(result, "vosk_recognizer_result");
    LOAD(final_result, "vosk_recognizer_final_result");
    LOAD(set_words, "vosk_recognizer_set_words");
#undef LOAD
    return 1;
}

static char *read_grammar(FILE *f) {
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END)) { fclose(f); return NULL; }
    long size = ftell(f);
    if (size <= 0 || size > 1024 * 1024 || fseek(f, 0, SEEK_SET)) { fclose(f); return NULL; }
    char *data = malloc((size_t)size + 1);
    if (!data) { fclose(f); return NULL; }
    size_t read = fread(data, 1, (size_t)size, f);
    fclose(f);
    if (read != (size_t)size) { free(data); return NULL; }
    data[read] = 0;
    return data;
}

static void json_line(const char *p) {
    if (!p) { fputs("{}", stdout); return; }
    for (; *p; ++p) if (*p != '\n' && *p != '\r') putchar(*p);
}

static int worker(float rate, char *grammar) {
    if (!grammar || !load_api()) { free(grammar); return 1; }
    setvbuf(stdout, NULL, _IONBF, 0);
    log_level(-1);
    void *model = model_new(".");
    if (!model) { free(grammar); return 2; }
    void *free_rec = NULL, *grm_rec = NULL;
    uint32_t generation = 0, size, next;
    static char pcm[262144];
    puts("ready");
    while (fread(&size, 4, 1, stdin) == 1 && size) {
        if (size > sizeof pcm || size % 2 || !fread(&next, 4, 1, stdin) ||
            fread(pcm, 1, size, stdin) != size) break;
        if (!free_rec || generation != next) {
            if (free_rec) rec_free(free_rec);
            if (grm_rec) rec_free(grm_rec);
            free_rec = rec_new(model, rate);
            grm_rec = grammar_new(model, rate, grammar);
            generation = next;
            if (!free_rec || !grm_rec) break;
            set_words(free_rec, 1);
            set_words(grm_rec, 1);
        }
        int status = rec_accept(free_rec, pcm, (int)size);
        int constrained_status = rec_accept(grm_rec, pcm, (int)size);
        if (status < 0 || constrained_status < 0) break;
        /* Both decoders see the exact same PCM. Let unrestricted endpointing
         * determine the phrase boundary; a short grammar path must never
         * cut a longer natural utterance or a negated instruction. */
        if (status) {
            fputs("{\"free\":", stdout);
            json_line(result(free_rec));
            fputs(",\"grammar\":", stdout);
            json_line(constrained_status ? result(grm_rec) : final_result(grm_rec));
            fputs("}", stdout);
            // FinalResult ends the grammar stream. Rebuild only this small
            // decoder if necessary; next PCM retains the unrestricted stream.
            if (!constrained_status) {
                rec_free(grm_rec);
                grm_rec = grammar_new(model, rate, grammar);
                if (!grm_rec) break;
                set_words(grm_rec, 1);
            }
        }
        puts("");
    }
    if (free_rec) rec_free(free_rec);
    if (grm_rec) rec_free(grm_rec);
    model_free(model);
    free(grammar);
    return 0;
}

#ifdef _WIN32
int wmain(int argc, wchar_t **argv) {
    if (argc != 4) return 1;
    char *grammar = read_grammar(_wfopen(argv[3], L"rb"));
    if (!SetCurrentDirectoryW(argv[1])) { free(grammar); return 1; }
    _setmode(_fileno(stdin), _O_BINARY);
    return worker((float)_wtoi(argv[2]), grammar);
}
#else
int main(int argc, char **argv) {
    if (argc != 4) return 1;
    char *grammar = read_grammar(fopen(argv[3], "rb"));
    if (chdir(argv[1])) { free(grammar); return 1; }
    return worker((float)atoi(argv[2]), grammar);
}
#endif
