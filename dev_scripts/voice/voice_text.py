"""Підготовка українського тексту до озвучки (спільна для синтезу та перевірки наголосів)."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import stress  # noqa: E402


def normalize_uk(text, with_stress=True):
    """Слова ВЕЛИКИМИ літерами нейроголос читає по літерах чи надто різко — переводимо в звичайний
    регістр (оклик лишається). Потім — наголоси зі словника (stress.py)."""
    text = re.sub(r"\b[А-ЯІЇЄҐ]{2,}\b", lambda m: m.group(0).lower(), text)
    # нове речення — з великої, але після «…» (пауза всередині фрази) регістр не чіпаємо
    text = re.sub(r"((?<![.…])[.!?]\s+)([а-яіїєґ])", lambda m: m.group(1) + m.group(2).upper(), text)
    text = text[:1].upper() + text[1:]
    return stress.apply(text) if with_stress else text
