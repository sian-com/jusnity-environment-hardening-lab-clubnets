"""lab_markup: 教材用の架空の表示部品（実在の製品ではありません）。

2.0.0 で、入力を HTML エスケープしてから埋め込むよう改めた（教材用の架空アドバイザリ LAB-ADV-2026-01 の修正版）。
"""
import html

__version__ = "2.0.0"


def render(text: str) -> str:
    return f"<p>{html.escape(text, quote=True)}</p>"
