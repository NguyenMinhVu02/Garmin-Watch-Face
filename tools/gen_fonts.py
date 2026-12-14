"""Sinh font bitmap (AngelCode BMFont .fnt + .png) cho Connect IQ từ file TTF.

Cách dùng:
    python gen_fonts.py <Nunito.ttf> <thư mục resources/fonts>

Cần Pillow. Nunito là font biến thiên (trục Weight 200..1000).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

VIET = ("ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚÝàáâãèéêìíòóôõùúýĂăĐđĨĩŨũƠơƯư"
        "ẠạẢảẤấẦầẨẩẪẫẬậẮắẰằẲẳẴẵẶặẸẹẺẻẼẽẾếỀềỂểỄễỆệỈỉỊịỌọỎỏỐốỒồỔổỖỗỘộ"
        "ỚớỜờỞởỠỡỢợỤụỦủỨứỪừỬửỮữỰựỲỳỴỵỶỷỸỹ")
ASCII = "".join(chr(c) for c in range(32, 127))

# (tên file, cỡ px, độ đậm, bộ ký tự, tracking px) - cỡ cho màn 390x390.
# Thiết kế khung 300, mặt đen r=139 phóng ra r=195 -> hệ số 1.403.
FONTS = [
    ("nunito_time", 147, 800, "0123456789", 0),        # 105 * 1.403; ép sát chữ số làm trong code (TIME_TRACK)
    ("nunito_date", 21, 500, ASCII + VIET, 0),          # 15 * 1.403
    ("nunito_label", 18, 400, "ABCDEFGHIJKLMNOPQRSTUVWXYZ ", 1),  # 13 * 1.403
    ("nunito_hr", 36, 600, "0123456789-", 0),           # 26 * 1.403
    ("nunito_step", 29, 600, "0123456789-", 0),         # 21 * 1.403
]

PAD = 2          # khoảng trống quanh mỗi glyph trong atlas
ATLAS_W = 512


def ink_bbox(font, ch: str, size: int):
    """Khung phần mực (l, t, r, b) tính từ gốc chữ (đường chân chữ, anchor ls)."""
    c = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(c).text((size, size * 3), ch, font=font, fill=255, anchor="ls")
    bb = c.getbbox()
    if bb is None:
        return (0, 0, 0, 0)
    return (bb[0] - size, bb[1] - size * 3, bb[2] - size, bb[3] - size * 3)


def build(ttf: Path, out_dir: Path, name: str, size: int, weight: int, chars: str,
          tracking: int = 0) -> None:
    font = ImageFont.truetype(str(ttf), size)
    font.set_variation_by_axes([weight])
    ascent, descent = font.getmetrics()

    # Đo khung ôm sát phần mực của từng glyph (getbbox của Pillow trả về khung theo
    # bước nhảy, có thể hẹp hơn phần mực -> Connect IQ cắt mất mép chữ).
    glyphs = []
    for ch in dict.fromkeys(chars):  # bỏ trùng, giữ thứ tự
        l, t, r, b = ink_bbox(font, ch, size)
        glyphs.append((ch, l, t, r, b, round(font.getlength(ch)) + tracking))

    # Xếp glyph theo hàng vào atlas.
    x = y = PAD
    row_h = 0
    places = []
    for ch, l, t, r, b, adv in glyphs:
        w, h = max(r - l, 0), max(b - t, 0)
        if x + w + PAD > ATLAS_W:
            x, y = PAD, y + row_h + PAD
            row_h = 0
        places.append((x, y))
        x += w + PAD
        row_h = max(row_h, h)
    atlas_h = y + row_h + PAD

    img = Image.new("RGBA", (ATLAS_W, atlas_h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    lines = [
        f'info face="Nunito" size={size} bold=0 italic=0 charset="" unicode=1 '
        f'stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing={PAD},{PAD}',
        f"common lineHeight={ascent + descent} base={ascent} scaleW={ATLAS_W} "
        f"scaleH={atlas_h} pages=1 packed=0",
        f'page id=0 file="{name}.png"',
        f"chars count={len(glyphs)}",
    ]
    for (ch, l, t, r, b, adv), (px, py) in zip(glyphs, places):
        w, h = max(r - l, 0), max(b - t, 0)
        if w and h:
            draw.text((px - l, py - t), ch, font=font, fill=(255, 255, 255, 255), anchor="ls")
        lines.append(
            f"char id={ord(ch)} x={px} y={py} width={w} height={h} "
            f"xoffset={l} yoffset={ascent + t} xadvance={adv} page=0 chnl=15"
        )

    # Connect IQ đọc độ sáng của màu (không đọc kênh alpha) để làm mịn mép chữ,
    # nên đặt R=G=B=alpha: mép chữ thành các mức xám chuyển tiếp.
    a = img.getchannel("A")
    img = Image.merge("RGBA", (a, a, a, a))
    img.save(out_dir / f"{name}.png")
    (out_dir / f"{name}.fnt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{name}: {len(glyphs)} glyph, atlas {ATLAS_W}x{atlas_h}, ascent={ascent}")


def main() -> None:
    ttf, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, size, weight, chars, tracking in FONTS:
        build(ttf, out_dir, name, size, weight, chars, tracking)


if __name__ == "__main__":
    main()
