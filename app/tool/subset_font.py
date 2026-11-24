"""生成学生端内置字体子集。

网页版若依赖 fonts.gstatic.com 取字体，国内网络下中文和音标可能显示成方框，因此打包子集字体：
- NotoSans：英文、数字与英语音标（IPA）。Noto Sans SC 缺大部分音标字形，所以单独一套。
- NotoSansSC：GB2312 全部 6763 个汉字与中文标点，作为后备字体。

用法（需要 fonttools）：
    PYTHONIOENCODING=utf-8 python tool/subset_font.py <NotoSans[wdth,wght].ttf> <NotoSansSC[wght].ttf>
两种字体均为 SIL Open Font License 1.1，许可证见 assets/fonts/OFL.txt。
"""

import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

OUT = Path(__file__).resolve().parent.parent / "assets" / "fonts"
IPA = "əɪʊæŋθʃʒɑɒɔɜʌðːˈˌ"


def latin_text() -> str:
    chars = {chr(c) for c in range(0x20, 0x7F)}
    chars.update(chr(c) for c in range(0x00A0, 0x0180))  # Latin-1 与扩展 A
    chars.update(chr(c) for c in range(0x0250, 0x0300))  # IPA 扩展与间隔修饰符
    chars.add("θ")  # 希腊字母区段，音标用
    chars.update("‘’“”…—–·•")
    return "".join(sorted(chars))


def chinese_text() -> str:
    chars = set()
    for hi in range(0xA1, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(bytes([hi, lo]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    chars.update("～￥、。，！？；：（）《》【】「」『』")
    return "".join(sorted(chars))


def build(src: str, family: str, text: str, axes: dict[str, float], check: str, weights: list[int]) -> None:
    for weight in weights:
        style = "Bold" if weight == 700 else "Regular"
        font = TTFont(src)
        if "fvar" in font:
            font = instancer.instantiateVariableFont(font, {**axes, "wght": weight})
        opts = subset.Options()
        opts.layout_features = ["*"]
        opts.name_IDs = ["*"]
        opts.notdef_outline = True
        sub = subset.Subsetter(opts)
        sub.populate(text=text)
        sub.subset(font)
        cmap = font.getBestCmap()
        missing = "".join(c for c in check if ord(c) not in cmap)
        out = OUT / f"{family}-{style}.ttf"
        font.save(out)
        print(f"{out.name}: {out.stat().st_size / 1024:.0f} KB，缺字形：{missing or '无'}")


def main(latin_src: str, sc_src: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    build(latin_src, "NotoSans", latin_text(), {"wdth": 100}, IPA + "Aa", [400, 700])
    build(sc_src, "NotoSansSC", chinese_text(), {}, "课屿学习习惯", [400])  # 中文只打常规体，减少约 2.4 MB 下载


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
