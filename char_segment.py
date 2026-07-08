# -*- coding: utf-8 -*-
"""
车牌字符分割工具 (Python版)
基于 char_segment.m v3.0 算法：
  1. 多策略二值化 (Otsu + 自适应 + 高阈值 + 色彩辅助)
  2. 连通域分析
  3. 分隔符去除
  4. 粘连字符拆分
  5. 重叠区域处理
  6. 灰度投影恢复缺失字符
"""
import cv2
import numpy as np
import os
import sys
import math

# --- config ---
plate_path = r'plate_corrected.png'
output_dir = r'segmented_chars'
# -------------

if len(sys.argv) > 1:
    plate_path = sys.argv[1]

# read image
img_array = np.fromfile(plate_path, np.uint8)
plate_img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
if plate_img is None:
    print("ERROR: Cannot read plate image.")
    sys.exit(1)

plate_h, plate_w = plate_img.shape[:2]
print(f"Plate image: {plate_w} x {plate_h}")

# ============================================================
# Step 1: Preprocessing
# ============================================================
gray = cv2.cvtColor(plate_img, cv2.COLOR_BGR2GRAY)
enhanced = cv2.equalizeHist(gray)
denoised = cv2.medianBlur(enhanced, 3)

# Color-assisted enhancement (blue plate: white chars on blue bg)
R = plate_img[:, :, 2].astype(np.float64)
G = plate_img[:, :, 1].astype(np.float64)
B = plate_img[:, :, 0].astype(np.float64)
color_enh = B - np.maximum(R, G)
color_enh = (color_enh - color_enh.min()) / (color_enh.max() - color_enh.min() + 1) * 255
color_enh_u8 = np.uint8(color_enh)
color_denoised = cv2.medianBlur(color_enh_u8, 3)

# ============================================================
# Step 2: Multi-strategy binarization
# ============================================================

# Strategy 1: Otsu
_, bw1 = cv2.threshold(denoised, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
if bw1.mean() > 128:
    bw1 = 255 - bw1
bw1 = bw1.astype(np.bool_)

# Strategy 2: Adaptive threshold
win_size = max(9, min(31, int(plate_w * 0.06)))
win_size = win_size + (1 - win_size % 2)  # make odd
bw2 = cv2.adaptiveThreshold(denoised, 255,
                            cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
                            cv2.THRESH_BINARY, win_size, -0.2 * 255)
if bw2.mean() > 128:
    bw2 = 255 - bw2
bw2 = bw2.astype(np.bool_)

# Strategy 3: High fixed threshold
gm = denoised.mean()
gs = denoised.std()
hi_th = max(85, min(175, gm + 0.6 * gs))
_, bw3 = cv2.threshold(denoised, hi_th, 255, cv2.THRESH_BINARY)
if bw3.mean() < 0.03 * 255:
    _, bw3 = cv2.threshold(denoised, gm + 0.3 * gs, 255, cv2.THRESH_BINARY)
if bw3.mean() > 128:
    bw3 = 255 - bw3
bw3 = bw3.astype(np.bool_)

# Strategy 4: Color-assisted Otsu
_, bw4 = cv2.threshold(color_denoised, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
if bw4.mean() > 128:
    bw4 = 255 - bw4
bw4 = bw4.astype(np.bool_)

strategies = [
    (bw1, "Otsu"),
    (bw2, "Adaptive"),
    (bw3, "HighThresh"),
    (bw4, "ColorAssist"),
]

# ============================================================
# Step 3: CC analysis on each binarization
# ============================================================

def extract_chars_cc(bw, plate_h, plate_w):
    """Extract characters via connected components"""
    # Remove small noise
    kernel = np.ones((2, 2), np.uint8)
    cleaned = cv2.morphologyEx(bw.astype(np.uint8), cv2.MORPH_OPEN, kernel)
    cleaned = cleaned.astype(np.bool_)

    n_labels, labels, stats, centroids = cv2.connectedComponentsWithStats(
        cleaned.astype(np.uint8), connectivity=8)

    chars = []
    rects = []
    min_area = max(15, int(plate_h * plate_w * 0.0005))
    min_h = plate_h * 0.12
    max_h = plate_h * 1.05
    min_w = plate_w * 0.012
    max_w = plate_w * 0.35

    for i in range(1, n_labels):
        x, y, w, h, area = stats[i]
        if area < min_area:
            continue
        if h < min_h or h > max_h:
            continue
        if w < min_w or w > max_w:
            continue

        char_img = bw[y:y+h, x:x+w]
        chars.append(char_img)
        rects.append([x, y, w, h])

    return chars, np.array(rects) if rects else np.empty((0, 4))


# Evaluate all strategies
best_chars = []
best_rects = np.empty((0, 4))
best_bw = bw1
best_score = -1
best_strat = 0

for si, (bw, name) in enumerate(strategies):
    chars, rects = extract_chars_cc(bw, plate_h, plate_w)
    n = len(chars)

    score = n * 1.0
    if n >= 3 and len(rects) > 0:
        widths = rects[:, 2]
        w_median = np.median(widths)
        if w_median > 0:
            w_consistency = 1.0 - np.std(widths) / max(w_median, 1)
            score += w_consistency * 2.0

    if si == 3 and n >= 3:
        score += 0.5

    # Prefer strategies with 7 chars
    if n == 7:
        score += 3.0

    print(f"  Strategy {si+1}({name}): {n} chars (score={score:.1f})")

    if score > best_score:
        best_score = score
        best_chars = chars
        best_rects = rects
        best_bw = bw
        best_strat = si

print(f"  Using {len(best_chars)} initial chars")

if len(best_chars) == 0:
    print("ERROR: No characters found.")
    sys.exit(1)

# Sort by x position
if len(best_rects) > 0:
    sx = np.argsort(best_rects[:, 0])
    best_chars = [best_chars[i] for i in sx]
    best_rects = best_rects[sx]

# ============================================================
# Step 4: Post-processing
# ============================================================

expected_char_w = plate_w / 8.5
max_single_w = expected_char_w * 1.35

# 4a: Merge close fragments (e.g., Chinese character broken into pieces)
def merge_narrow_fragments(chars, rects, bw, expected_char_w, max_single_w):
    """Merge narrow adjacent fragments into one character"""
    if len(chars) < 2:
        return chars, rects
    merged_chars = []
    merged_rects = []
    i = 0
    while i < len(chars):
        r = rects[i]
        if r[2] < expected_char_w * 0.4 and i + 1 < len(chars):
            merge_group = [i]
            merge_x1 = r[0]
            merge_y1 = r[1]
            merge_x2 = r[0] + r[2]
            merge_y2 = r[1] + r[3]
            j = i + 1
            while j < len(chars):
                r_j = rects[j]
                gap_j = r_j[0] - merge_x2
                if gap_j < expected_char_w * 0.3 and r_j[2] < expected_char_w * 0.45:
                    merge_group.append(j)
                    merge_x2 = r_j[0] + r_j[2]
                    merge_y1 = min(merge_y1, r_j[1])
                    merge_y2 = max(merge_y2, r_j[1] + r_j[3])
                    j += 1
                else:
                    break
            if len(merge_group) > 1:
                merged_w = merge_x2 - merge_x1
                merged_h = merge_y2 - merge_y1
                if merged_w <= max_single_w:
                    merged_char = bw[int(merge_y1):int(merge_y2),
                                      int(merge_x1):int(merge_x2)]
                    merged_chars.append(merged_char)
                    merged_rects.append([merge_x1, merge_y1, merged_w, merged_h])
                    print(f"  Merged {len(merge_group)} fragments #{merge_group[0]}-#{merge_group[-1]} → w={merged_w:.0f}")
                    i = j
                    continue
        merged_chars.append(chars[i])
        merged_rects.append(r.tolist())
        i += 1
    return merged_chars, np.array(merged_rects)

# 4a: Merge narrow fragments (first pass)
best_chars, best_rects = merge_narrow_fragments(
    best_chars, best_rects, best_bw, expected_char_w, max_single_w)
if len(best_rects) > 0:
    sx = np.argsort(best_rects[:, 0])
    best_chars = [best_chars[i] for i in sx]
    best_rects = best_rects[sx]

# 4a.5: If after merging we have < 7 chars, supplement from simple Otsu
if len(best_chars) < 7:
    print(f"  Supplementing missing chars (have {len(best_chars)})...")
    # Use simple Otsu on raw gray (no equalizeHist to avoid over-connecting)
    gray_raw = cv2.cvtColor(plate_img, cv2.COLOR_BGR2GRAY)
    gray_denoised = cv2.medianBlur(gray_raw, 3)
    _, bw_simple = cv2.threshold(gray_denoised, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    if bw_simple.mean() > 128: bw_simple = 255 - bw_simple

    n_labels, labels, stats_o, _ = cv2.connectedComponentsWithStats(bw_simple, connectivity=8)
    existing_x_ranges = [(r[0], r[0]+r[2]) for r in best_rects]

    added = 0
    for i in range(1, n_labels):
        x, y, cw, ch, area = stats_o[i]
        if area < 50: continue
        if ch < plate_h * 0.15: continue
        if cw < 8 or cw > plate_w * 0.45: continue
        if x <= 2 or x + cw >= plate_w - 2: continue

        cx = x + cw / 2
        is_new = True
        for ex1, ex2 in existing_x_ranges:
            if ex1 - 5 <= cx <= ex2 + 5:
                is_new = False
                break

        if is_new:
            new_char = bw_simple[y:y+ch, x:x+cw].astype(np.bool_)
            best_chars.append(new_char)
            best_rects = np.vstack([best_rects, [x, y, cw, ch]])
            existing_x_ranges.append((x, x+cw))
            added += 1
            print(f"    Added char at x={x} w={cw}")

    if added > 0 and len(best_rects) > 0:
        sx = np.argsort(best_rects[:, 0])
        best_chars = [best_chars[i] for i in sx]
        best_rects = best_rects[sx]

# 4b: Remove separator dots (small dots between chars 2 and 3)
if len(best_chars) >= 5:
    areas = best_rects[:, 2] * best_rects[:, 3]
    widths = best_rects[:, 2]
    heights = best_rects[:, 3]
    median_area = np.median(areas)
    median_w = np.median(widths)
    median_h = np.median(heights)

    keep = np.ones(len(best_chars), dtype=bool)
    for i in range(len(best_chars)):
        w_i, h_i, area_i = widths[i], heights[i], areas[i]
        is_dot = (area_i < median_area * 0.18 and
                  w_i < median_w * 0.35 and
                  h_i < median_h * 0.60)
        if is_dot:
            cy = best_rects[i, 1] + h_i / 2
            if abs(cy - plate_h / 2) < plate_h * 0.3:
                keep[i] = False
                print(f"  Removed dot # {i} (area={area_i:.0f} w={w_i})")

    best_chars = [best_chars[i] for i in range(len(best_chars)) if keep[i]]
    best_rects = best_rects[keep]

# 4c: Try horizontal erosion to separate weakly-connected chars
def simple_extract_chars(bw_img, plate_h, plate_w):
    """Simplified CC extraction without morphological opening"""
    n_labels, labels, stats, centroids = cv2.connectedComponentsWithStats(
        bw_img.astype(np.uint8), connectivity=8)
    chars = []
    rects = []
    min_area = max(15, int(plate_h * plate_w * 0.0005))
    min_h = plate_h * 0.12
    max_h = plate_h * 1.05
    min_w = plate_w * 0.012
    max_w = plate_w * 0.35
    for i in range(1, n_labels):
        x, y, w, h, area = stats[i]
        if area < min_area: continue
        if h < min_h or h > max_h: continue
        if w < min_w or w > max_w: continue
        chars.append(bw_img[y:y+h, x:x+w])
        rects.append([x, y, w, h])
    return chars, np.array(rects) if rects else np.empty((0, 4))

if len(best_chars) < 7:
    # Light horizontal erosion to separate touching characters
    se_h = cv2.getStructuringElement(cv2.MORPH_RECT, (3, 1))
    bw_eroded = cv2.erode(best_bw.astype(np.uint8), se_h, iterations=1)
    # Use simple extraction (no opening) to preserve thin strokes
    chars2, rects2 = simple_extract_chars(bw_eroded, plate_h, plate_w)
    if len(chars2) > len(best_chars):
        print(f"  Erosion improved: {len(best_chars)} → {len(chars2)} chars")
        if len(rects2) > 0 and len(chars2) <= 10:
            best_chars = chars2
            best_rects = rects2
            sx = np.argsort(best_rects[:, 0])
            best_chars = [best_chars[i] for i in sx]
            best_rects = best_rects[sx]
            # Re-run separator dot removal
            if len(best_chars) >= 5:
                areas = best_rects[:, 2] * best_rects[:, 3]
                widths = best_rects[:, 2]
                heights = best_rects[:, 3]
                median_area = np.median(areas)
                median_w = np.median(widths)
                median_h = np.median(heights)
                keep = np.ones(len(best_chars), dtype=bool)
                for k in range(len(best_chars)):
                    w_i, h_i, area_i = widths[k], heights[k], areas[k]
                    is_dot = (area_i < median_area * 0.18 and
                              w_i < median_w * 0.35 and
                              h_i < median_h * 0.60)
                    if is_dot:
                        cy = best_rects[k, 1] + h_i / 2
                        if abs(cy - plate_h / 2) < plate_h * 0.3:
                            keep[k] = False
                best_chars = [best_chars[i] for i in range(len(best_chars)) if keep[i]]
                best_rects = best_rects[keep]

            # Re-merge any fragments after erosion
            best_chars, best_rects = merge_narrow_fragments(
                best_chars, best_rects, best_bw, expected_char_w, max_single_w)
            if len(best_rects) > 0:
                sx = np.argsort(best_rects[:, 0])
                best_chars = [best_chars[i] for i in sx]
                best_rects = best_rects[sx]

# 4d: Split wide regions (merged/connected chars)
vertical_proj = np.sum(best_bw.astype(np.float64), axis=0)
sigma = max(1.5, plate_w * 0.01)
ksize = int(math.ceil(3 * sigma))
gauss_k = np.exp(-np.arange(-ksize, ksize+1)**2 / (2*sigma**2))
gauss_k /= gauss_k.sum()
proj_smooth = np.convolve(vertical_proj, gauss_k, mode='same')
proj_norm = proj_smooth / max(proj_smooth.max(), 1)

new_chars = []
new_rects = []

for i in range(len(best_chars)):
    r = best_rects[i]
    cw = r[2]
    if cw > max_single_w and cw > expected_char_w * 1.2:
        print(f"  Wide region #{i} (w={cw}, expected={expected_char_w:.0f})")

        # Try projection-based split
        x1, y1 = int(r[0]), int(r[1])
        x2 = x1 + cw
        y2 = y1 + int(r[3])

        local_proj = proj_norm[x1:x2]
        min_valley = np.median(local_proj) * 0.3
        valleys = []
        for j in range(1, len(local_proj) - 1):
            if local_proj[j] < min_valley and local_proj[j] < local_proj[j-1] and local_proj[j] < local_proj[j+1]:
                valleys.append(j)

        if len(valleys) >= 1:
            # Find the best split point near the middle
            mid = cw // 2
            best_v = min(valleys, key=lambda v: abs(v - mid) + local_proj[v] * 10)
            split_pt = x1 + best_v
            min_w = int(plate_w * 0.012)

            if split_pt - x1 > min_w and x2 - split_pt > min_w:
                # Left part
                char1 = best_bw[y1:y2, x1:split_pt]
                if np.sum(char1) >= 5:
                    new_chars.append(char1)
                    new_rects.append([x1, y1, split_pt - x1, y2 - y1])
                # Right part
                char2 = best_bw[y1:y2, split_pt:x2]
                if np.sum(char2) >= 5:
                    new_chars.append(char2)
                    new_rects.append([split_pt, y1, x2 - split_pt, y2 - y1])
                continue

        # If projection split fails, do even split
        n_sub = max(2, round(cw / expected_char_w))
        part_w = cw // n_sub
        for p in range(n_sub):
            sx1 = x1 + p * part_w
            sx2 = x1 + (p + 1) * part_w if p < n_sub - 1 else x2
            sw = sx2 - sx1
            if sw >= plate_w * 0.01:
                char_img = best_bw[y1:y2, sx1:sx2]
                if np.sum(char_img) >= 5:
                    new_chars.append(char_img)
                    new_rects.append([sx1, y1, sw, y2 - y1])
        continue

    # Normal width - keep as is
    new_chars.append(best_chars[i])
    new_rects.append(r.tolist())

best_chars = new_chars
best_rects = np.array(new_rects) if new_rects else np.empty((0, 4))

# Re-sort
if len(best_rects) > 0:
    sx = np.argsort(best_rects[:, 0])
    best_chars = [best_chars[i] for i in sx]
    best_rects = best_rects[sx]

# 4e: Handle overlaps
if len(best_chars) >= 2:
    skip = np.zeros(len(best_chars), dtype=bool)
    for i in range(len(best_chars)):
        if skip[i]:
            continue
        r1 = best_rects[i]
        x1_s, x1_e = r1[0], r1[0] + r1[2]
        area1 = r1[2] * r1[3]

        for j in range(i + 1, len(best_chars)):
            if skip[j]:
                continue
            r2 = best_rects[j]
            x2_s, x2_e = r2[0], r2[0] + r2[2]
            area2 = r2[2] * r2[3]

            overlap_x = min(x1_e, x2_e) - max(x1_s, x2_s)
            if overlap_x <= 0:
                continue

            min_w = min(r1[2], r2[2])
            overlap_ratio = overlap_x / max(min_w, 1)

            if overlap_ratio > 0.4:
                area_ratio = min(area1, area2) / max(area1, area2)
                h_ratio = min(r1[3], r2[3]) / max(r1[3], r2[3])

                if area_ratio < 0.25:
                    if area1 < area2:
                        skip[i] = True
                    else:
                        skip[j] = True
                    print(f"  Removed overlapping fragment")
                elif h_ratio < 0.80:
                    if r1[3] < r2[3]:
                        skip[i] = True
                    else:
                        skip[j] = True
                    print(f"  Removed shorter overlap")
                else:
                    # Merge
                    nx1 = min(r1[0], r2[0])
                    ny1 = min(r1[1], r2[1])
                    nx2 = max(r1[0]+r1[2], r2[0]+r2[2])
                    ny2 = max(r1[1]+r1[3], r2[1]+r2[3])
                    best_rects[i] = [nx1, ny1, nx2-nx1, ny2-ny1]
                    best_chars[i] = best_bw[int(ny1):int(ny2), int(nx1):int(nx2)]
                    skip[j] = True
                    print(f"  Merged overlapping regions")

                if skip[i]:
                    break

    best_chars = [best_chars[i] for i in range(len(best_chars)) if not skip[i]]
    best_rects = best_rects[~skip] if len(best_rects) > 0 else best_rects

# 4f: Try to recover missing chars using gray projection
if len(best_chars) < 7:
    print(f"  Only {len(best_chars)} chars, trying gray projection recovery...")

    gray_proj = np.sum(gray.astype(np.float64), axis=0)
    gray_smooth = np.convolve(gray_proj, np.ones(3)/3, mode='same')
    gray_smooth = gray_smooth.flatten()

    # Find local maxima
    w_peak = max(2, int(plate_w * 0.012))
    peaks = []
    for k in range(w_peak, len(gray_smooth) - w_peak):
        left_max = gray_smooth[k-w_peak:k].max()
        right_max = gray_smooth[k+1:k+w_peak+1].max()
        if gray_smooth[k] > left_max and gray_smooth[k] > right_max:
            peaks.append((k, gray_smooth[k]))

    peaks.sort(key=lambda x: x[1], reverse=True)
    edge_margin = int(plate_w * 0.03)
    max_peak_height = peaks[0][1] if peaks else 1
    recovered = 0

    for p_center, p_height in peaks[:12]:
        if len(best_chars) + recovered >= 7:
            break
        if p_center < edge_margin or p_center > plate_w - edge_margin:
            continue
        if p_height < max_peak_height * 0.20:
            continue

        # Check if already covered
        is_new = True
        for r in best_rects:
            cx1, cx2 = r[0], r[0] + r[2]
            if cx1 - 5 <= p_center <= cx2 + 5:
                is_new = False
                break

        if is_new:
            half_w = int(expected_char_w * 0.55)
            px1 = max(0, p_center - half_w)
            px2 = min(plate_w, p_center + half_w)

            if len(best_rects) > 0:
                median_y1 = int(np.median(best_rects[:, 1]))
                median_y2 = int(np.median(best_rects[:, 1] + best_rects[:, 3]))
                median_h = median_y2 - median_y1
            else:
                median_y1 = 0
                median_y2 = plate_h
                median_h = plate_h

            search_y1 = max(0, int(median_y1 - median_h * 0.2))
            search_y2 = min(plate_h, int(median_y2 + median_h * 0.2))

            col_slice = best_bw[search_y1:search_y2, px1:px2]
            row_proj = np.sum(col_slice.astype(np.float64), axis=1)
            row_th = max(row_proj.max() * 0.12, 1)
            valid_rows = np.where(row_proj > row_th)[0]

            if len(valid_rows) >= 3:
                py1 = search_y1 + valid_rows[0] - 2
                py2 = search_y1 + valid_rows[-1] + 1
                py1 = max(search_y1, min(py1, int(median_y1 + median_h*0.15)))
                py2 = min(search_y2, max(py2, int(median_y2 - median_h*0.15)))
                new_h = py2 - py1
                new_char = best_bw[py1:py2, px1:px2]
                n_white = np.sum(new_char)

                if n_white >= 5 and (px2-px1) >= plate_w*0.012 and new_h >= median_h*0.45:
                    best_chars.append(new_char)
                    best_rects = np.vstack([best_rects, [px1, py1, px2-px1, new_h]])
                    recovered += 1
                    print(f"    Recovered char at x={p_center}")

    if len(best_rects) > 0:
        sx = np.argsort(best_rects[:, 0])
        best_chars = [best_chars[i] for i in sx]
        best_rects = best_rects[sx]

# 4g: Force-split chars using projection valleys (for remaining merged chars)
# When we have < 7 chars, check each char region for internal valleys
if len(best_chars) < 7 and len(best_chars) > 0:
    # Compute vertical projection on the best binarization
    full_proj = np.sum(best_bw.astype(np.float64), axis=0)
    # Smooth for valley detection
    sigma_v = max(1.0, expected_char_w * 0.08)
    kv = int(math.ceil(2 * sigma_v))
    gk = np.exp(-np.arange(-kv, kv+1)**2 / (2*sigma_v**2))
    gk /= gk.sum()
    proj_s = np.convolve(full_proj, gk, mode='same')

    split_chars = []
    split_rects = []
    for i in range(len(best_chars)):
        r = best_rects[i]
        x1, x2 = int(r[0]), int(r[0] + r[2])
        # Only check regions wider than 60% of expected char width
        if r[2] < expected_char_w * 0.6:
            split_chars.append(best_chars[i])
            split_rects.append(r.tolist())
            continue

        # Get local projection
        local_p = proj_s[x1:x2]
        if len(local_p) < 5:
            split_chars.append(best_chars[i])
            split_rects.append(r.tolist())
            continue

        # Find significant valleys (projection < 25% of local max)
        local_max = local_p.max()
        if local_max == 0:
            split_chars.append(best_chars[i])
            split_rects.append(r.tolist())
            continue

        valley_threshold = local_max * 0.25
        valleys = []
        for j in range(2, len(local_p) - 2):
            if (local_p[j] < valley_threshold and
                local_p[j] < local_p[j-1] and local_p[j] < local_p[j+1] and
                local_p[j] < local_p[j-2] and local_p[j] < local_p[j+2]):
                valleys.append(j)

        if len(valleys) == 0:
            split_chars.append(best_chars[i])
            split_rects.append(r.tolist())
            continue

        # Filter valleys to find meaningful splits (avoid edge valleys)
        min_char_w = expected_char_w * 0.35
        good_valleys = []
        for v in valleys:
            abs_v = x1 + v
            # Valley should be well inside the region
            if v > min_char_w and v < r[2] - min_char_w:
                # And should be a real valley, not just noise
                left_max = local_p[max(0, v-5):v].max() if v >= 5 else local_p[:v].max()
                right_max = local_p[v+1:min(len(local_p), v+6)].max() if v+6 <= len(local_p) else local_p[v+1:].max()
                if local_p[v] < left_max * 0.5 and local_p[v] < right_max * 0.5:
                    good_valleys.append((v, local_p[v]))

        if len(good_valleys) == 0:
            split_chars.append(best_chars[i])
            split_rects.append(r.tolist())
            continue

        # Use the best valley (deepest)
        good_valleys.sort(key=lambda x: x[1])
        best_valley = good_valleys[0][0]
        split_x = x1 + best_valley

        # Create two sub-regions
        y1, y2 = int(r[1]), int(r[1] + r[3])
        # Left part
        left_w = split_x - x1
        if left_w >= min_char_w:
            left_char = best_bw[y1:y2, x1:split_x]
            if np.sum(left_char) >= 5:
                split_chars.append(left_char)
                split_rects.append([x1, y1, left_w, y2 - y1])
        # Right part
        right_w = x2 - split_x
        if right_w >= min_char_w:
            right_char = best_bw[y1:y2, split_x:x2]
            if np.sum(right_char) >= 5:
                split_chars.append(right_char)
                split_rects.append([split_x, y1, right_w, y2 - y1])

        if len(split_rects) > len(split_chars) - (1 if left_w >= min_char_w else 0) - (1 if right_w >= min_char_w else 0):
            pass  # Splitting was done
        else:
            # Splitting failed, keep original
            split_chars.append(best_chars[i])
            split_rects.append(r.tolist())
        print(f"  Force-split region x={x1}-{x2} at x={split_x} (valley depth={good_valleys[0][1]:.0f})")

    best_chars = split_chars
    best_rects = np.array(split_rects) if split_rects else np.empty((0, 4))
    if len(best_rects) > 0:
        sx = np.argsort(best_rects[:, 0])
        best_chars = [best_chars[i] for i in sx]
        best_rects = best_rects[sx]

# Remove duplicates: if two chars overlap significantly (>40%), keep wider one
if len(best_chars) >= 2:
    keep = np.ones(len(best_chars), dtype=bool)
    for i in range(len(best_chars)):
        if not keep[i]:
            continue
        r1 = best_rects[i]
        x1_s, x1_e = r1[0], r1[0] + r1[2]
        for j in range(i + 1, len(best_chars)):
            if not keep[j]:
                continue
            r2 = best_rects[j]
            x2_s, x2_e = r2[0], r2[0] + r2[2]
            overlap = min(x1_e, x2_e) - max(x1_s, x2_s)
            if overlap > 0:
                overlap_ratio = overlap / min(r1[2], r2[2])
                if overlap_ratio > 0.4:
                    # Keep the wider one (likely more complete character)
                    if r1[2] >= r2[2]:
                        keep[j] = False
                        print(f"  Removed duplicate char at x={r2[0]:.0f} (overlaps x={r1[0]:.0f})")
                    else:
                        keep[i] = False
                        print(f"  Removed duplicate char at x={r1[0]:.0f} (overlaps x={r2[0]:.0f})")
                        break

    best_chars = [best_chars[i] for i in range(len(best_chars)) if keep[i]]
    best_rects = best_rects[keep]

# ============================================================
# Step 5: Output
# ============================================================
n_chars = len(best_chars)
print(f"\nFinal result: {n_chars} characters")

# Create output directory
os.makedirs(output_dir, exist_ok=True)

# Save individual characters and create visualization
char_details = []
for i in range(n_chars):
    r = best_rects[i]
    char_img = (best_chars[i].astype(np.uint8) * 255)

    # Normalize to 42x24 (matching MATLAB output)
    norm_h, norm_w = 42, 24
    resized = cv2.resize(char_img, (norm_w, norm_h), interpolation=cv2.INTER_AREA)

    fname = f'char_{i+1:02d}.png'
    fpath = os.path.join(output_dir, fname)
    cv2.imencode('.png', resized)[1].tofile(fpath)

    detail = f"  #{i+1}: x={r[0]:.0f} y={r[1]:.0f} w={r[2]:.0f} h={r[3]:.0f}"
    char_details.append(detail)
    print(detail)

# Create a summary visualization
viz_h = 80
viz_w_total = 0
viz_chars = []
for i in range(n_chars):
    r = best_rects[i]
    char_img = (best_chars[i].astype(np.uint8) * 255)
    h, w = char_img.shape
    ratio = viz_h / max(h, 1)
    new_w = max(8, int(w * ratio))
    resized = cv2.resize(char_img, (new_w, viz_h), interpolation=cv2.INTER_AREA)
    viz_chars.append(resized)
    viz_w_total += new_w + 4

viz = np.ones((viz_h + 30, viz_w_total + 10), dtype=np.uint8) * 255
cx = 5
for i, vc in enumerate(viz_chars):
    h, w = vc.shape
    viz[5:5+h, cx:cx+w] = vc
    # Label
    cv2.putText(viz, str(i+1), (cx + w//2 - 5, viz_h + 22),
                cv2.FONT_HERSHEY_SIMPLEX, 0.45, 0, 1)
    cx += w + 4

viz_path = os.path.join(output_dir, '_overview.png')
cv2.imencode('.png', viz)[1].tofile(viz_path)
print(f"\nOverview saved: {viz_path}")
print(f"Individual chars saved to: {output_dir}/")

# Also save for display
local_viz = 'char_segmentation_result.png'
cv2.imencode('.png', viz)[1].tofile(local_viz)
print(f"Saved: {local_viz}")

# Create GUI-style display with plate + bounding boxes + colored chars
print(f"\nCreating GUI-style display...")
colors_bgr = [(0, 0, 255), (255, 140, 0), (0, 180, 0), (0, 0, 200),
              (180, 0, 180), (200, 160, 0), (0, 80, 255)]
margin = 15; title_h = 35; label_h = 30; gap = 8
ph, pw = plate_img.shape[:2]
subplot_w = min((pw - gap*(n_chars-1)) // n_chars, 75)
subplot_h = 110; char_area_h = subplot_h - label_h
total_w = pw + margin*2; total_h = ph + title_h + subplot_h + margin*3 + 30

gui = np.ones((total_h, total_w, 3), dtype=np.uint8) * 245
cv2.putText(gui, f'Character Segmentation: {n_chars} chars found',
            (margin, title_h - 5), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (30, 30, 150), 2)

# Draw plate with bounding boxes
plate_viz = plate_img.copy()
for i, r in enumerate(best_rects):
    x1, y1 = int(r[0]), int(r[1])
    x2, y2 = int(r[0]+r[2]), int(r[1]+r[3])
    c = colors_bgr[i % len(colors_bgr)]
    cv2.rectangle(plate_viz, (x1, y1), (x2, y2), c, 2)
    cv2.putText(plate_viz, str(i+1), (x1 + int(r[2])//2 - 6, y1 - 4),
                cv2.FONT_HERSHEY_SIMPLEX, 0.4, c, 2)

gui[title_h+5:title_h+5+ph, margin:margin+pw] = plate_viz
cv2.putText(gui, 'Plate + bounding boxes', (margin, title_h+ph+18),
            cv2.FONT_HERSHEY_SIMPLEX, 0.35, (120, 120, 120), 1)

# Characters in subplot grid
char_y = title_h + ph + 40
start_x = margin + (pw - (subplot_w*n_chars + gap*(n_chars-1))) // 2
for i in range(n_chars):
    sx = start_x + i*(subplot_w + gap)
    gui[char_y:char_y+char_area_h, sx:sx+subplot_w] = 235
    # Draw char
    ci = (best_chars[i].astype(np.uint8) * 255)
    ch, cw = ci.shape
    scale = min((subplot_w-8)/max(cw,1), (char_area_h-8)/max(ch,1))
    nw, nh = max(1, int(cw*scale)), max(1, int(ch*scale))
    ri = cv2.resize(ci, (nw, nh))
    ox, oy = sx+(subplot_w-nw)//2, char_y+(char_area_h-nh)//2
    colored = np.zeros((nh, nw, 3), dtype=np.uint8)
    colored[ri < 128] = colors_bgr[i % len(colors_bgr)]
    colored[ri >= 128] = [255, 255, 255]
    gui[oy:oy+nh, ox:ox+nw] = colored
    cv2.rectangle(gui, (sx, char_y), (sx+subplot_w, char_y+char_area_h), (180, 180, 180), 1)
    cv2.putText(gui, str(i+1), (sx+subplot_w//2-5, char_y+char_area_h+label_h-5),
                cv2.FONT_HERSHEY_SIMPLEX, 0.45, (30, 30, 150), 2)

gui_path = 'char_segmentation_display.png'
cv2.imencode('.png', gui)[1].tofile(gui_path)
print(f"GUI display saved: {gui_path}")
