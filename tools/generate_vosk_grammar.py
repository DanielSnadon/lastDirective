#!/usr/bin/env python3
"""Build a finite Russian language model prompt for the fictional game's UI.
No acoustic model is retrained. Vosk's bundled model must contain the chosen
words; the optional --model validation reports missing tokens before release.
Only the grammar decoder is constrained; the parallel decoder supplies
negative/conflicting evidence and preserves longer natural phrases.
"""
import argparse
import json
from pathlib import Path

LETTERS = ("а", "бэ", "си", "дэ", "е", "эф", "джи", "эйч", "ай", "джей", "ка", "эль", "эм", "эн", "оу", "пи")
ALT_LETTERS = ("эй", "вэ", "це", "эс", "э", "гэ", "аш", "кей", "пэ")
LONG_LETTERS = ("альфа", "браво", "чарли", "дельта", "дима", "эхо", "фокстрот", "гольф", "отель", "индия", "джульетта", "кило", "лима", "майк", "ноябрь", "оскар", "папа")
ROWS = ("один", "два", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять")
MARKERS = ("клетка", "клетку", "позиция", "позицию", "ячейка", "ячейку", "точка", "сектор", "координата")
# All these are model vocabulary forms, including ё used by the acoustic model.
# The shorter synonyms for rare in-game nouns avoid lexicon OOV.
OBJECTS = ("пулемёт", "миномёт", "пво", "зенит", "зенит ка", "зенит ку", "зенитная пушка", "зенитное орудие",
           "пушка", "противотанковую пушку", "радар", "рлс", "катушку теслы",
           "снайпер", "снайпера", "авиация", "авиацию", "авиа удар", "залп", "артиллерия", "импульс", "эми")
ACTIONS = ("выбери", "выбрать", "выдели", "усиль", "усилить", "улучшить", "прокачать", "обновить", "почини", "ремонт", "снеси",
           "активируй", "включи навык на", "смени цель на", "выбери мощность на",
           "скорострельность на", "мощность на")
PLACES = ("мост", "мельницу", "брод", "высоту", "склад", "ворота",
          "причал", "ангар", "маяк", "кран", "док", "форт")
GENERAL = ("следующая волна", "начать волну", "запусти волну", "начни волну",
           "пауза", "стоп", "продолжай", "помощь", "покажи команды",
           "покажи карту противника", "покажи карту врага", "покажи мою карту", "моя карта",
           "закрой карту противника", "открой отряды", "закрой отряды", "скорость два",
           "скорость один", "ускорить", "замедлить", "отмена", "подтверждаю снос",
           "поставь на паузу", "снять паузу", "начать заново", "вернуться в меню",
           "не сдаваться", "держись", "держимся", "так держать", "мы справимся", "ура",
           "огонь на себя", "вызываю огонь на себя", "огонь по своим координатам")
UNITS = ("пехоту", "бтр", "дрон", "танк", "бегуна", "тяжёлого", "тень", "искру", "щит", "мотылька")
BRANCHES = ("импульс", "метеор", "призма", "призму", "титан", "маяк", "молния",
            "фокус", "шквал", "иней", "рой", "купол", "полюс", "эхо",
            "мощность", "мощи", "темпа", "скорострельность")
# «метеорный» is absent as a single word in the bundled lexicon; the
# explicit split form is mapped to the same literal in-game skill.
SKILLS = ("вспышка", "шквал", "метеор ный круг", "ледяное кольцо",
          "звёздный луч", "перехват", "титан", "холодный след", "подсветка",
          "тёплый круг", "разряд", "северное сияние", "точный выстрел", "тройное эхо")
SUPPORT = ("авиа удар", "авиация", "залп", "артиллерия", "импульс", "эми")



def build():
    phrases = {"[unk]", "не", "нет", "или", "и", "потом", "затем", "пожалуйста"}
    phrases.update(GENERAL)
    # Sprint 19 exact natural examples, each model word was validated
    # against the actual bundled Russian lexicon. T-one does not use this.
    natural = Path(__file__).with_name("voice_natural_grammar.json")
    phrases.update(json.loads(natural.read_text(encoding="utf-8")))
    for letter in LETTERS + ALT_LETTERS:
        for row in ROWS:
            for cell in (f"{letter} {row}", f"{row} {letter}"):
                phrases.update((cell, "клетка " + cell, "позиция " + cell))
    for letter in LONG_LETTERS:
        for row in ROWS:
            phrases.update((f"клетка {letter} {row}", f"клетка {row} {letter}",
                            f"позиция {letter} {row}", f"позиция {row} {letter}"))
    for marker in MARKERS:
        for letter in LETTERS + LONG_LETTERS:
            phrases.add(f"{marker} {letter} один")
        for row in ROWS:
            phrases.add(f"{marker} {row} а")
    # Vosk's runtime language model is a smoothed bigram over these phrases.
    # Enumerate transitions for every coordinate start without duplicating
    # every full utterance for every possible object and cell.
    leads = tuple(f"{obj} на" for obj in OBJECTS) + ACTIONS
    for lead in leads:
        for first in LETTERS + ROWS:
            second = "а" if first in ROWS else "один"
            phrases.add(f"{lead} {first} {second}")
        phrases.add(f"{lead} клетку дэ шесть")
        for place in PLACES:
            phrases.add(f"{lead} {place}")
    for obj in OBJECTS:
        phrases.update((obj, f"поставь {obj} на а один", f"построй {obj} на а один",
                        f"не ставь {obj}", f"не {obj} на а один"))
    # All named in-game paths and skill names occur at the same finite
    # grammar boundaries, including exact coordinate shorthand.
    for branch in BRANCHES:
        for lead in ("выбери ветку", "выбираю ветку", "путь", "улучшение ветки", "выбери специализацию"):
            phrases.add(f"{lead} {branch}")
            phrases.add(f"{lead} {branch} на дэ шесть")
    for action in SKILLS + SUPPORT:
        phrases.add(action)
        phrases.add(f"активируй {action}")
        phrases.add(f"включи навык {action} на дэ шесть")
        for first in LETTERS + ROWS:
            second = "а" if first in ROWS else "один"
            phrases.add(f"{action} {first} {second}")
            phrases.add(f"{action} на {first} {second}")
    phrases.update(("улучшение ветки", "улучшение ветки на дэ шесть", "улучшить выбранную башню"))
    for unit in UNITS:
        phrases.update((f"отправь {unit}", f"пошли {unit}"))
    for row in ROWS:
        phrases.update((f"клетка {row} или", f"позиция {row} и",
                        f"не клетка {row}", f"выбери {row} а"))
    return sorted(phrases)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", type=Path, help="Local extracted Vosk model to verify word coverage")
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[1] / "addons/voice_win/grammar.json")
    args = parser.parse_args()
    phrases = build()
    if args.model:
        import vosk
        vosk.SetLogLevel(-1)
        m = vosk.Model(str(args.model))
        missing = sorted({word for phrase in phrases for word in phrase.split() if m.vosk_model_find_word(word) < 0})
        if missing:
            raise SystemExit("Outside acoustic lexicon: " + ", ".join(missing))
    args.out.write_text(json.dumps(phrases, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(phrases)} phrases; {args.out}")
if __name__ == "__main__":
    main()
