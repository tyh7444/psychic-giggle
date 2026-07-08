import cv2
import numpy as np
import math
import os
import sys

INPUT_IMAGE = 'teacher_photo.jpg'
OUTPUT_DIR = 'segmented_chars'

ROTATION_ANGLE = -2.5

def rotate_image(img, angle_deg):
    h, w = img.shape[:2]
    center = (w // 2, h // 2)
    rotation_matrix = cv2.getRotationMatrix2D(center, angle_deg, 1.0)
    cos = abs(rotation_matrix[0, 0])
    sin = abs(rotation_matrix[0, 1])
    new_w = int(h * sin + w * cos)
    new_h = int(h * cos + w * sin)
    rotation_matrix[0, 2] += new_w / 2 - center[0]
    rotation_matrix[1, 2] += new_h / 2 - center[1]
    rotated = cv2.warpAffine(img, rotation_matrix, (new_w, new_h),
                             borderMode=cv2.BORDER_CONSTANT,
                             borderValue=(0, 0, 0))
    return rotated

def detect_plate_by_color(img, min_area=500):
    h, w = img.shape[:2]
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    lower_blue1 = np.array([100, 43, 46])
    upper_blue1 = np.array([130, 255, 255])
    lower_blue2 = np.array([100, 30, 30])
    upper_blue2 = np.array([140, 255, 255])
    mask1 = cv2.inRange(hsv, lower_blue1, upper_blue1)
    mask2 = cv2.inRange(hsv, lower_blue2, upper_blue2)
    blue_mask = cv2.bitwise_or(mask1, mask2)
    B = img[:, :, 0].astype(np.float64)
    G = img[:, :, 1].astype(np.float64)
    R = img[:, :, 2].astype(np.float64)
    rgb_blue = ((B > R + G) & (B > 50) & (B < 180)).astype(np.uint8) * 255
    combined = cv2.bitwise_or(blue_mask, rgb_blue)
    kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (7, 7))
    closed = cv2.morphologyEx(combined, cv2.MORPH_CLOSE, kernel)
    cleaned = cv2.morphologyEx(closed, cv2.MORPH_OPEN,
                               cv2.getStructuringElement(cv2.MORPH_RECT, (3, 3)))
    contours, _ = cv2.findContours(cleaned, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    if not contours:
        return None, 0, 0
    candidates = []
    for cnt in contours:
        area = cv2.contourArea(cnt)
        if area < min_area:
            continue
        rect = cv2.minAreaRect(cnt)
        box = cv2.boxPoints(rect)
        box_w = np.linalg.norm(box[0] - box[1])
        box_h = np.linalg.norm(box[1] - box[2])
        if box_w < box_h:
            box_w, box_h = box_h, box_w
        ar = box_w / max(box_h, 1)
        if 1.5 < ar < 7:
            candidates.append((area, box, rect[2], ar))
    if not candidates:
        for cnt in contours:
            area = cv2.contourArea(cnt)
            if area < min_area:
                continue
            rect = cv2.minAreaRect(cnt)
            box = cv2.boxPoints(rect)
            box_w = np.linalg.norm(box[0] - box[1])
            box_h = np.linalg.norm(box[1] - box[2])
            if box_w < box_h:
                box_w, box_h = box_h, box_w
            ar = box_w / max(box_h, 1)
            if 1.2 < ar < 10:
                candidates.append((area, box, rect[2], ar))
    if not candidates:
        return None, 0, 0
    candidates.sort(key=lambda x: x[0], reverse=True)
    area, box, angle, ar = candidates[0]
    score = min(1.0, area / 30000)
    return box.astype(np.float32), score, angle

def order_points(pts):
    pts_arr = np.array(pts, dtype=np.float32)
    center = pts_arr.mean(axis=0)
    angles = np.arctan2(pts_arr[:, 1] - center[1], pts_arr[:, 0] - center[0])
    sorted_idx = np.argsort(angles)
    sorted_pts = pts_arr[sorted_idx]
    rect = np.zeros((4, 2), dtype=np.float32)
    rect[0] = sorted_pts[3]
    rect[1] = sorted_pts[2]
    rect[2] = sorted_pts[1]
    rect[3] = sorted_pts[0]
    return rect

def warp_plate(img, corners, target_ratio=440/140):
    ordered = order_points(corners)
    (tl, tr, br, bl) = ordered
    max_width = max(int(np.linalg.norm(tr - tl)), int(np.linalg.norm(br - bl)))
    max_height = max(int(np.linalg.norm(bl - tl)), int(np.linalg.norm(br - tr)))
    calc_height = int(max_width / target_ratio)
    if max_height > calc_height * 1.5:
        final_height = int(calc_height * 1.3)
    else:
        final_height = max(max_height, calc_height)
    final_width = max_width
    dst = np.array([
        [0, 0],
        [final_width - 1, 0],
        [final_width - 1, final_height - 1],
        [0, final_height - 1]
    ], dtype=np.float32)
    M = cv2.getPerspectiveTransform(ordered, dst)
    warped = cv2.warpPerspective(img, M, (final_width, final_height))
    return warped

def extract_chars_cc(bw, plate_h, plate_w):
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

def segment_chars(plate_img):
    plate_h, plate_w = plate_img.shape[:2]
    print(f"Plate image: {plate_w} x {plate_h}")

    gray = cv2.cvtColor(plate_img, cv2.COLOR_BGR2GRAY)
    enhanced = cv2.equalizeHist(gray)
    denoised = cv2.medianBlur(enhanced, 3)

    R = plate_img[:, :, 2].astype(np.float64)
    G = plate_img[:, :, 1].astype(np.float64)
    B = plate_img[:, :, 0].astype(np.float64)
    color_enh = B - np.maximum(R, G)
    color_enh = (color_enh - color_enh.min()) / (color_enh.max() - color_enh.min() + 1) * 255
    color_enh_u8 = np.uint8(color_enh)
    color_denoised = cv2.medianBlur(color_enh_u8, 3)

    _, bw1 = cv2.threshold(denoised, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    if bw1.mean() > 128:
        bw1 = 255 - bw1
    bw1 = bw1.astype(np.bool_)

    win_size = max(9, min(31, int(plate_w * 0.06)))
    win_size = win_size + (1 - win_size % 2)
    bw2 = cv2.adaptiveThreshold(denoised, 255,
                                cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
                                cv2.THRESH_BINARY, win_size, -0.2 * 255)
    if bw2.mean() > 128:
        bw2 = 255 - bw2
    bw2 = bw2.astype(np.bool_)

    gm = denoised.mean()
    gs = denoised.std()
    hi_th = max(85, min(175, gm + 0.6 * gs))
    _, bw3 = cv2.threshold(denoised, hi_th, 255, cv2.THRESH_BINARY)
    if bw3.mean() < 0.03 * 255:
        _, bw3 = cv2.threshold(denoised, gm + 0.3 * gs, 255, cv2.THRESH_BINARY)
    if bw3.mean() > 128:
        bw3 = 255 - bw3
    bw3 = bw3.astype(np.bool_)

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

    best_chars = []
    best_rects = np.empty((0, 4))
    best_bw = bw1
    best_score = -1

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
        if n == 7:
            score += 3.0
        print(f"  Strategy {si+1}({name}): {n} chars (score={score:.1f})")
        if score > best_score:
            best_score = score
            best_chars = chars
            best_rects = rects
            best_bw = bw

    print(f"  Using {len(best_chars)} initial chars")

    if len(best_rects) > 0:
        sx = np.argsort(best_rects[:, 0])
        best_chars = [best_chars[i] for i in sx]
        best_rects = best_rects[sx]

    expected_char_w = plate_w / 8.5
    max_single_w = expected_char_w * 1.35

    def merge_narrow_fragments(chars, rects, bw, expected_char_w, max_single_w):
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
                        i = j
                        continue
            merged_chars.append(chars[i])
            merged_rects.append(r.tolist())
            i += 1
        return merged_chars, np.array(merged_rects)

    best_chars, best_rects = merge_narrow_fragments(
        best_chars, best_rects, best_bw, expected_char_w, max_single_w)

    if len(best_rects) > 0:
        sx = np.argsort(best_rects[:, 0])
        best_chars = [best_chars[i] for i in sx]
        best_rects = best_rects[sx]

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
        best_chars = [best_chars[i] for i in range(len(best_chars)) if keep[i]]
        best_rects = best_rects[keep]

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
                mid = cw // 2
                best_v = min(valleys, key=lambda v: abs(v - mid) + local_proj[v] * 10)
                split_pt = x1 + best_v
                min_w = int(plate_w * 0.012)
                if split_pt - x1 > min_w and x2 - split_pt > min_w:
                    char1 = best_bw[y1:y2, x1:split_pt]
                    if np.sum(char1) >= 5:
                        new_chars.append(char1)
                        new_rects.append([x1, y1, split_pt - x1, y2 - y1])
                    char2 = best_bw[y1:y2, split_pt:x2]
                    if np.sum(char2) >= 5:
                        new_chars.append(char2)
                        new_rects.append([split_pt, y1, x2 - split_pt, y2 - y1])
                    continue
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
        new_chars.append(best_chars[i])
        new_rects.append(r.tolist())

    best_chars = new_chars
    best_rects = np.array(new_rects) if new_rects else np.empty((0, 4))

    if len(best_rects) > 0:
        sx = np.argsort(best_rects[:, 0])
        best_chars = [best_chars[i] for i in sx]
        best_rects = best_rects[sx]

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
                    elif h_ratio < 0.80:
                        if r1[3] < r2[3]:
                            skip[i] = True
                        else:
                            skip[j] = True
                    else:
                        nx1 = min(r1[0], r2[0])
                        ny1 = min(r1[1], r2[1])
                        nx2 = max(r1[0]+r1[2], r2[0]+r2[2])
                        ny2 = max(r1[1]+r1[3], r2[1]+r2[3])
                        best_rects[i] = [nx1, ny1, nx2-nx1, ny2-ny1]
                        best_chars[i] = best_bw[int(ny1):int(ny2), int(nx1):int(nx2)]
                        skip[j] = True
                    if skip[i]:
                        break
        best_chars = [best_chars[i] for i in range(len(best_chars)) if not skip[i]]
        best_rects = best_rects[~skip] if len(best_rects) > 0 else best_rects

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
                        if r1[2] >= r2[2]:
                            keep[j] = False
                        else:
                            keep[i] = False
                            break
        best_chars = [best_chars[i] for i in range(len(best_chars)) if keep[i]]
        best_rects = best_rects[keep]

    n_chars = len(best_chars)
    print(f"\nFinal result: {n_chars} characters")

    os.makedirs(OUTPUT_DIR, exist_ok=True)

    for i in range(n_chars):
        r = best_rects[i]
        char_img = (best_chars[i].astype(np.uint8) * 255)
        norm_h, norm_w = 42, 24
        resized = cv2.resize(char_img, (norm_w, norm_h), interpolation=cv2.INTER_AREA)
        fname = f'char_{i+1:02d}.png'
        fpath = os.path.join(OUTPUT_DIR, fname)
        cv2.imencode('.png', resized)[1].tofile(fpath)
        print(f"  #{i+1}: x={r[0]:.0f} y={r[1]:.0f} w={r[2]:.0f} h={r[3]:.0f}")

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
        cv2.putText(viz, str(i+1), (cx + w//2 - 5, viz_h + 22),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, 0, 1)
        cx += w + 4

    viz_path = os.path.join(OUTPUT_DIR, '_overview.png')
    cv2.imencode('.png', viz)[1].tofile(viz_path)
    print(f"\nOverview saved: {viz_path}")

    colors_bgr = [(0, 0, 255), (255, 140, 0), (0, 180, 0), (0, 0, 200),
                  (180, 0, 180), (200, 160, 0), (0, 80, 255)]
    margin = 15; title_h = 35; label_h = 30; gap = 8
    ph, pw = plate_img.shape[:2]
    subplot_w = min((pw - gap*(n_chars-1)) // n_chars, 75) if n_chars > 0 else 75
    subplot_h = 110; char_area_h = subplot_h - label_h
    total_w = pw + margin*2; total_h = ph + title_h + subplot_h + margin*3 + 30

    gui = np.ones((total_h, total_w, 3), dtype=np.uint8) * 245
    cv2.putText(gui, f'Character Segmentation: {n_chars} chars found',
                (margin, title_h - 5), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (30, 30, 150), 2)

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

    if n_chars > 0:
        char_y = title_h + ph + 40
        start_x = margin + (pw - (subplot_w*n_chars + gap*(n_chars-1))) // 2
        for i in range(n_chars):
            sx = start_x + i*(subplot_w + gap)
            gui[char_y:char_y+char_area_h, sx:sx+subplot_w] = 235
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

    return best_chars, best_rects

def main():
    print("="*50)
    print("  教师照片专属脚本 - 倾斜校正 + 字符分割")
    print("="*50)
    print(f"  输入图像: {INPUT_IMAGE}")
    print(f"  预旋转角度: {ROTATION_ANGLE}°")
    print("="*50)

    img_array = np.fromfile(INPUT_IMAGE, np.uint8)
    img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
    if img is None:
        print(f"ERROR: 无法读取图像 {INPUT_IMAGE}")
        sys.exit(1)

    h, w = img.shape[:2]
    print(f"\n原始图像尺寸: {w} x {h}")

    print(f"\n[1/4] 应用预旋转 ({ROTATION_ANGLE}°)...")
    rotated = rotate_image(img, ROTATION_ANGLE)
    rot_h, rot_w = rotated.shape[:2]
    print(f"  旋转后尺寸: {rot_w} x {rot_h}")

    print("\n[2/4] 检测车牌区域 (颜色检测)...")
    corners, score, angle = detect_plate_by_color(rotated, min_area=500)
    if corners is None:
        print("  颜色检测失败，尝试边缘检测...")
        gray = cv2.cvtColor(rotated, cv2.COLOR_BGR2GRAY)
        blurred = cv2.GaussianBlur(gray, (5, 5), 0)
        lo, hi = auto_canny(blurred)
        edges = cv2.Canny(blurred, lo, hi)
        kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5))
        closed = cv2.morphologyEx(edges, cv2.MORPH_CLOSE, kernel)
        contours, _ = cv2.findContours(closed, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        plate_like = []
        for cnt in contours:
            area = cv2.contourArea(cnt)
            if area < 2000:
                continue
            rect = cv2.minAreaRect(cnt)
            box = cv2.boxPoints(rect)
            box_w = np.linalg.norm(box[0] - box[1])
            box_h = np.linalg.norm(box[1] - box[2])
            if box_w < box_h:
                box_w, box_h = box_h, box_w
            ar = box_w / max(box_h, 1)
            if 1.5 < ar < 7:
                plate_like.append((area, box, rect[2]))
        if plate_like:
            plate_like.sort(key=lambda x: x[0], reverse=True)
            _, corners, angle = plate_like[0]
            corners = corners.astype(np.float32)
            score = min(1.0, plate_like[0][0] / 30000)
            print(f"  边缘检测找到车牌区域")
        else:
            print("ERROR: 无法检测到车牌区域")
            sys.exit(1)

    print(f"  检测分数: {score:.2f}, 角度: {angle:.1f}°")

    print("\n[3/4] 透视变换校正...")
    plate_img = warp_plate(rotated, corners)
    ph, pw = plate_img.shape[:2]
    print(f"  校正后车牌尺寸: {pw} x {ph}")

    cv2.imencode('.png', plate_img)[1].tofile('plate_corrected.png')
    print(f"  已保存: plate_corrected.png")

    print("\n[4/4] 字符分割...")
    segment_chars(plate_img)

    print("\n" + "="*50)
    print("  处理完成！")
    print("="*50)

def auto_canny(image, sigma=0.33):
    v = np.median(image)
    lower = int(max(0, (1.0 - sigma) * v))
    upper = int(min(255, (1.0 + sigma) * v))
    return lower, upper

if __name__ == '__main__':
    main()