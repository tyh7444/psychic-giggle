# -*- coding: utf-8 -*-
"""
车牌字符分割 GUI 显示
调用 char_segment.py 的分割逻辑，生成 GUI 风格的展示图

用法: python char_segment_gui.py [plate_image]
"""
import cv2
import numpy as np
import os
import sys

# 导入 char_segment 的核心函数
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from char_segment import segment_characters  # 需要先在 char_segment.py 导出该函数


def create_gui_display(plate_img, chars, rects, output_path):
    """创建类似 MATLAB GUI 的显示图像"""
    ph, pw = plate_img.shape[:2]
    n = len(chars)

    margin = 20
    title_h = 40
    label_h = 30
    gap = 10

    top_h = ph + 60
    char_display_h = 130
    total_w = pw + margin * 2
    total_h = top_h + char_display_h + margin * 3

    canvas = np.ones((total_h, total_w, 3), dtype=np.uint8) * 245

    # 标题
    cv2.putText(canvas, f'Plate Character Segmentation: {n} characters found',
                (margin, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.65, (30, 30, 150), 2)

    # 车牌 + 彩色边界框
    plate_display = plate_img.copy()
    colors = [(0, 0, 255), (0, 140, 255), (0, 180, 0), (200, 0, 0),
              (180, 0, 180), (0, 160, 160), (255, 80, 0)]
    for i, r in enumerate(rects):
        x1, y1, x2, y2 = int(r[0]), int(r[1]), int(r[0]+r[2]), int(r[1]+r[3])
        color = colors[i % len(colors)]
        cv2.rectangle(plate_display, (x1, y1), (x2, y2), color, 2)
        cv2.putText(plate_display, str(i+1), (x1 + int(r[2])//2 - 8, y1 - 5),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, color, 2)

    y_offset = margin + title_h
    canvas[y_offset:y_offset+ph, margin:margin+pw] = plate_display
    cv2.putText(canvas, 'Plate image + bounding boxes',
                (margin, y_offset + ph + 20), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (100, 100, 100), 1)

    # 字符子图 (类似 GUI 的 subplot 布局)
    char_y = y_offset + ph + 55
    subplot_w = min((pw - gap*(n-1)) // n, 80)
    subplot_h = char_display_h - label_h
    start_x = margin + (pw - (subplot_w * n + gap * (n-1))) // 2

    for i in range(n):
        sx = start_x + i * (subplot_w + gap)
        # 背景
        canvas[char_y:char_y+subplot_h, sx:sx+subplot_w] = 235

        # 字符缩放
        ci = chars[i]
        ch, cw = ci.shape
        scale = min((subplot_w - 8) / max(cw, 1), (subplot_h - 8) / max(ch, 1))
        nw, nh = max(1, int(cw*scale)), max(1, int(ch*scale))
        resized = cv2.resize(ci.astype(np.uint8)*255, (nw, nh))
        ox = sx + (subplot_w - nw)//2
        oy = char_y + (subplot_h - nh)//2
        # 为每个字符着色
        rc = np.zeros((nh, nw, 3), dtype=np.uint8)
        rc[resized < 128] = colors[i % len(colors)]
        rc[resized >= 128] = [255, 255, 255]
        canvas[oy:oy+nh, ox:ox+nw] = rc

        # 边框 + 标签
        cv2.rectangle(canvas, (sx, char_y), (sx+subplot_w, char_y+subplot_h), (180, 180, 180), 1)
        cv2.putText(canvas, str(i+1), (sx + subplot_w//2 - 5, char_y + subplot_h + label_h - 5),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, (30, 30, 150), 2)

    cv2.imencode('.png', canvas)[1].tofile(output_path)
    print(f"Display saved: {output_path}")
    return canvas


if __name__ == '__main__':
    input_path = sys.argv[1] if len(sys.argv) > 1 else 'plate_corrected.png'

    img_array = np.fromfile(input_path, np.uint8)
    plate_img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
    if plate_img is None:
        print(f"ERROR: Cannot read {input_path}")
        sys.exit(1)

    print(f"Plate: {plate_img.shape[1]}x{plate_img.shape[0]}")

    # 使用 char_segment.py 的完整分割函数
    from char_segment import (
        segment_characters as _seg,  # fallback
        extract_chars_cc, merge_narrow_fragments, gray, plate_h, plate_w,
        best_chars, best_rects, best_bw, expected_char_w, max_single_w,
        bw1, bw3, strategies
    )
    print("Please run char_segment.py directly for segmentation.")
    print("This script is for display purposes.")
    print(f"Using image: {input_path}")
