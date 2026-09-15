#!/usr/bin/env python3
"""Генератор MEM-файла ПЗУ для ЛР «Проектирование контроллера UART».

Вариант 1 (Айдаров А.К.): пять сообщений в кодировке ASCII.
Размер ПЗУ 2**MEM_WIDTH слов, хвост добивается нулями — иначе Vivado
сообщит о частичной инициализации памяти и в кристалле ПЗУ будет пустым.
"""

MEM_WIDTH = 7  # 128 слов

MESSAGES = [
    ("RES", "Результат выполнения операции",        "rEsult- "),
    ("FMT", "Операнд не соответствует формату",     "ERROR:foRmaT dAta"),
    ("PAR", "Ошибка чётности данных",               "ErRor: pAriTY uArT"),
    ("FRM", "Ошибка формата кадра",                 "ErroR: FoRMat daTA UArt"),
    ("BTH", "Ошибка формата кадра и чётности",      "ERRoR- UArT"),
]


def main() -> None:
    words, notes, addr_map = [], [], []
    for tag, descr, text in MESSAGES:
        a0 = len(words)
        for ch in text:
            words.append(ord(ch))
            notes.append(f"Адрес: {len(words)-1:02X}h, Символ: {ch!r}")
        addr_map.append((tag, descr, text, a0, len(words) - 1))

    size = 1 << MEM_WIDTH
    assert len(words) <= size, f"сообщения не влезают в ПЗУ: {len(words)} > {size}"

    lines = [f"{w:02X} // {n}" for w, n in zip(words, notes)]
    lines += [f"00 // Адрес: {a:02X}h, не используется" for a in range(len(words), size)]

    with open("mem/AA_ROM.mem", "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print(f"MEM_WIDTH = {MEM_WIDTH}  ({size} слов), занято {len(words)}")
    print(f"{'Сообщение':<34} {'A0':>4} {'A1':>4}  длина  текст")
    for tag, descr, text, a0, a1 in addr_map:
        print(f"{descr:<34} {a0:02X}h {a1:02X}h  {len(text):>5}  «{text}»")


if __name__ == "__main__":
    main()
