# -*- coding: utf-8 -*-
"""
车牌透视校正工具 (v2.0 改进版)
- 针对倾斜照片优化：自动角度检测 + 多策略轮廓查找
- 同时兼容正常照片（保持原有精度）
- 改进点：
  1. 自适应Canny阈值（基于图像统计）
  2. 多策略检测：四边形 → 旋转矩形 → Hough线检测
  3. 角度排序角点（对旋转鲁棒）
  4. 预旋转 + 透视变换两步校正
  5. 多级epsilon逼近
"""
import cv2
import numpy as np
import os
import sys
import math

# --- config -------------------------------------------------
# 支持命令行参数：python straighten_plate.py <image_path>
if len(sys.argv) > 1:
    input_path = sys.argv[1]
else:
    input_path = r'C:\Users\赵文远\OneDrive\图片\屏幕快照\屏幕截图 2026-07-03 162201.png'
# ------------------------------------------------------------

# fix stdout encoding if possible
try:
    if sys.stdout.encoding != 'utf-8':
        sys.stdout.reconfigure(encoding='utf-8')
except Exception:
    pass


def auto_canny(image, sigma=0.33):
    """自适应Canny阈值：基于图像中位数自动计算"""
    v = np.median(image)
    lower = int(max(0, (1.0 - sigma) * v))
    upper = int(min(255, (1.0 + sigma) * v))
    return lower, upper


def order_points_angle(pts):
    """基于角度的角点排序：从中心出发按角度排序，对旋转矩形更鲁棒"""
    pts = np.array(pts, dtype=np.float32)
    center = pts.mean(axis=0)
    angles = np.arctan2(pts[:, 1] - center[1], pts[:, 0] - center[0])
    # 按角度排序（从 -pi 到 +pi）
    sorted_idx = np.argsort(angles)
    sorted_pts = pts[sorted_idx]
    # 四个角的顺序：右上(角度最大)、右下、左下、左上(角度最小)
    # 调整为 TL, TR, BR, BL
    rect = np.zeros((4, 2), dtype=np.float32)
    rect[0] = sorted_pts[3]  # 左上（角度最小 → 最负）
    rect[1] = sorted_pts[2]  # 右上
    rect[2] = sorted_pts[1]  # 右下
    rect[3] = sorted_pts[0]  # 左下
    return rect


def order_points_classic(pts):
    """经典角点排序（sum/diff方法），对近乎水平的矩形效果好"""
    pts = np.array(pts, dtype=np.float32)
    rect = np.zeros((4, 2), dtype=np.float32)
    s = pts.sum(axis=1)
    rect[0] = pts[np.argmin(s)]   # TL
    rect[2] = pts[np.argmax(s)]   # BR
    diff = np.diff(pts, axis=1)
    rect[1] = pts[np.argmin(diff)]  # TR
    rect[3] = pts[np.argmax(diff)]  # BL
    return rect


def order_points(pts):
    """自适应角点排序：自动选择最佳方法"""
    pts_arr = np.array(pts, dtype=np.float32)
    # 先用经典方法
    classic = order_points_classic(pts_arr)
    # 检查经典排序是否合理（宽大于高，且无交叉）
    w_top = np.linalg.norm(classic[1] - classic[0])
    w_bot = np.linalg.norm(classic[2] - classic[3])
    h_left = np.linalg.norm(classic[3] - classic[0])
    h_right = np.linalg.norm(classic[2] - classic[1])
    avg_w = (w_top + w_bot) / 2
    avg_h = (h_left + h_right) / 2
    # 如果宽高比合理（宽>高），经典方法有效
    if avg_w > avg_h and min(w_top, w_bot) > 0 and min(h_left, h_right) > 0:
        return classic
    # 否则用角度排序
    return order_points_angle(pts_arr)


def detect_plate_by_color(img, min_area=500):
    """通过蓝色颜色特征检测车牌（与MATLAB plate_locate的color方法一致）
    适用于蓝色车牌，对边缘不清晰的照片效果最好。
    返回: (corners_4x2, score) 或 (None, 0)
    """
    h, w = img.shape[:2]

    # 转换到HSV色彩空间检测蓝色
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)

    # 蓝色在HSV中的范围（中国蓝牌）
    lower_blue1 = np.array([100, 43, 46])
    upper_blue1 = np.array([130, 255, 255])
    lower_blue2 = np.array([100, 30, 30])
    upper_blue2 = np.array([140, 255, 255])

    mask1 = cv2.inRange(hsv, lower_blue1, upper_blue1)
    mask2 = cv2.inRange(hsv, lower_blue2, upper_blue2)
    blue_mask = cv2.bitwise_or(mask1, mask2)

    # RGB空间的蓝色检测（补充）
    B = img[:, :, 0].astype(np.float64)
    G = img[:, :, 1].astype(np.float64)
    R = img[:, :, 2].astype(np.float64)
    rgb_blue = ((B > R + G) & (B > 50) & (B < 180)).astype(np.uint8) * 255

    # 合并HSV和RGB检测
    combined = cv2.bitwise_or(blue_mask, rgb_blue)

    # 形态学处理：连接邻近蓝色区域
    kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (7, 7))
    closed = cv2.morphologyEx(combined, cv2.MORPH_CLOSE, kernel)

    # 去除小噪点
    min_blue = max(100, int(h * w * 0.0005))
    cleaned = cv2.morphologyEx(closed, cv2.MORPH_OPEN,
                               cv2.getStructuringElement(cv2.MORPH_RECT, (3, 3)))

    # 找到蓝色连通区域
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
        # 放宽比例条件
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


def detect_plate_by_contour(edges, gray, min_area=3000):
    """通过轮廓检测车牌四边形
    返回: (corners_4x2, score) 或 (None, 0)
    """
    contours, _ = cv2.findContours(edges, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    candidates = []

    for cnt in contours:
        area = cv2.contourArea(cnt)
        if area < min_area:
            continue
        peri = cv2.arcLength(cnt, True)

        # 多级epsilon尝试
        for eps in [0.01, 0.02, 0.03, 0.05]:
            approx = cv2.approxPolyDP(cnt, eps * peri, True)
            if len(approx) == 4:
                rect = cv2.minAreaRect(cnt)
                box = cv2.boxPoints(rect)
                box_w = np.linalg.norm(box[0] - box[1])
                box_h = np.linalg.norm(box[1] - box[2])
                if box_w < box_h:
                    box_w, box_h = box_h, box_w
                ar = box_w / max(box_h, 1)
                if 1.2 < ar < 8:
                    candidates.append((area, approx, eps, ar))
                break  # 找到4边形就不再尝试更大epsilon

    if not candidates:
        return None, 0

    # 按面积排序，取最大
    candidates.sort(key=lambda x: x[0], reverse=True)
    area, approx, eps, ar = candidates[0]
    score = min(1.0, area / 50000)  # 面积分数
    return approx.reshape(4, 2).astype(np.float32), score


def detect_plate_by_rotated_rect(edges, gray, min_area=3000):
    """通过最小面积旋转矩形检测车牌（适用于不能找到精确4边形的情况）
    返回: (corners_4x2, score, angle_deg) 或 (None, 0, 0)
    """
    contours, _ = cv2.findContours(edges, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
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
        angle = rect[2]
        # 标准化角度：minAreaRect的角度，对接近水平的矩形，角度接近0或90
        # 对旋转矩形，angle是[-90, 0)中与水平轴的夹角
        if 1.5 < ar < 7:
            candidates.append((area, box, angle, ar))

    if not candidates:
        return None, 0, 0

    candidates.sort(key=lambda x: x[0], reverse=True)
    area, box, angle, ar = candidates[0]
    score = min(1.0, area / 50000) * 0.8  # 旋转矩形分数略低于精确四边形
    return box.astype(np.float32), score, angle


def detect_plate_by_hough(edges, gray):
    """通过Hough线检测找到车牌边界（备用策略）"""
    lines = cv2.HoughLinesP(edges, 1, np.pi / 180, threshold=50,
                            minLineLength=80, maxLineGap=20)
    if lines is None or len(lines) < 4:
        return None, 0

    lines = lines.reshape(-1, 4)

    # 按角度分为水平线和垂直线
    horizontal = []
    vertical = []
    for x1, y1, x2, y2 in lines:
        angle = abs(math.atan2(y2 - y1, x2 - x1) * 180 / np.pi)
        if angle < 30 or angle > 150:
            horizontal.append((x1, y1, x2, y2))
        elif 60 < angle < 120:
            vertical.append((x1, y1, x2, y2))

    if len(horizontal) < 2 or len(vertical) < 2:
        return None, 0

    # 按位置排序取最外层的线
    horizontal.sort(key=lambda l: (l[1] + l[3]) / 2)  # 按Y排序
    vertical.sort(key=lambda l: (l[0] + l[2]) / 2)    # 按X排序

    top_line = horizontal[0]
    bottom_line = horizontal[-1]
    left_line = vertical[0]
    right_line = vertical[-1]

    # 计算四条线的交点作为角点
    def line_intersection(l1, l2):
        x1, y1, x2, y2 = l1
        x3, y3, x4, y4 = l2
        denom = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        if abs(denom) < 1e-6:
            return None
        px = ((x1*y2 - y1*x2) * (x3 - x4) - (x1 - x2) * (x3*y4 - y3*x4)) / denom
        py = ((x1*y2 - y1*x2) * (y3 - y4) - (y1 - y2) * (x3*y4 - y3*x4)) / denom
        return np.array([px, py])

    tl = line_intersection(top_line, left_line)
    tr = line_intersection(top_line, right_line)
    br = line_intersection(bottom_line, right_line)
    bl = line_intersection(bottom_line, left_line)

    corners = [tl, tr, br, bl]
    if any(c is None for c in corners):
        return None, 0

    corners = np.array(corners, dtype=np.float32)
    return corners, 0.6  # Hough线得分较低


def pre_rotate_image(img, angle_deg):
    """预旋转图像使车牌大致水平"""
    if abs(angle_deg) < 3:
        return img, 1.0, 0  # 角度足够小，不需要预旋转

    h, w = img.shape[:2]
    center = (w // 2, h // 2)
    rotation_matrix = cv2.getRotationMatrix2D(center, angle_deg, 1.0)
    # 计算旋转后的画布大小
    cos = abs(rotation_matrix[0, 0])
    sin = abs(rotation_matrix[0, 1])
    new_w = int(h * sin + w * cos)
    new_h = int(h * cos + w * sin)
    # 调整平移
    rotation_matrix[0, 2] += new_w / 2 - center[0]
    rotation_matrix[1, 2] += new_h / 2 - center[1]
    rotated = cv2.warpAffine(img, rotation_matrix, (new_w, new_h),
                             borderMode=cv2.BORDER_CONSTANT,
                             borderValue=(0, 0, 0))
    return rotated, 1.0, angle_deg


def estimate_plate_angle(corners):
    """从角点估计车牌的旋转角度"""
    if corners is None or len(corners) < 4:
        return 0
    ordered = order_points(corners)
    tl, tr, br, bl = ordered
    # 顶部边的角度
    top_angle = math.atan2(tr[1] - tl[1], tr[0] - tl[0]) * 180 / np.pi
    # 底部边的角度
    bot_angle = math.atan2(br[1] - bl[1], br[0] - bl[0]) * 180 / np.pi
    return (top_angle + bot_angle) / 2


def validate_plate_region(corners, img_w, img_h, strategy="", angle=0):
    """验证检测到的区域是否可能为车牌（过滤明显误检）"""
    if corners is None or len(corners) < 4:
        return False, "no corners"

    ordered = order_points(corners)
    (tl, tr, br, bl) = ordered

    # 计算区域宽度和高度
    region_w = max(np.linalg.norm(tr - tl), np.linalg.norm(br - bl))
    region_h = max(np.linalg.norm(bl - tl), np.linalg.norm(br - tr))

    # 宽高比
    ar = region_w / max(region_h, 1)

    # 图像本身的宽高比（判断是否为车牌特写）
    img_ar = img_w / max(img_h, 1)
    is_plate_closeup = (2.2 < img_ar < 5.5)

    # 判断是否为倾斜车牌特写：旋转矩形覆盖大部分图像 + 有明显旋转角度
    abs_angle = abs(angle)
    is_tilted_closeup = (strategy in ("rotated_rect", "color") and abs_angle > 8)

    # 判断是否为车牌填满画面：minAreaRect本身的宽高比接近车牌比例
    # 即使图像整体AR不像车牌，如果检测到的矩形是车牌比例，也应接受
    is_plate_filling_frame = (strategy in ("rotated_rect", "color") and ar > 2.0)

    # 检查1：区域面积限制
    img_area = img_w * img_h
    region_area = region_w * region_h
    if is_tilted_closeup or is_plate_filling_frame:
        max_area_ratio = 0.95  # 倾斜特写/填满画面最宽松
    elif is_plate_closeup:
        max_area_ratio = 0.92
    else:
        max_area_ratio = 0.80
    if region_area > img_area * max_area_ratio:
        return False, f"region too large ({region_area/img_area*100:.0f}% of image)"

    # 检查2：宽度限制
    if is_tilted_closeup or is_plate_filling_frame:
        max_width_ratio = 1.0  # 允许覆盖全宽
    elif is_plate_closeup:
        max_width_ratio = 0.98
    else:
        max_width_ratio = 0.95
    if region_w > img_w * max_width_ratio:
        return False, f"region too wide ({region_w/img_w*100:.0f}% of image width)"

    # 检查3：高度限制
    if is_tilted_closeup or is_plate_filling_frame:
        max_height_ratio = 1.0
    elif is_plate_closeup:
        max_height_ratio = 0.95
    else:
        max_height_ratio = 0.90
    if region_h > img_h * max_height_ratio:
        return False, f"region too tall ({region_h/img_h*100:.0f}% of image height)"

    # 检查4：宽高比范围
    if strategy == "hough_lines":
        ar_range = (0.8, 10)
    elif is_tilted_closeup:
        ar_range = (1.0, 8)
    else:
        ar_range = (1.2, 8)
    if ar < ar_range[0] or ar > ar_range[1]:
        return False, f"bad aspect ratio {ar:.1f}"

    # 检查5：所有角点应在图像范围内（允许少量溢出）
    for pt in ordered:
        if pt[0] < -20 or pt[0] > img_w + 20 or pt[1] < -20 or pt[1] > img_h + 20:
            return False, "corners out of bounds"

    return True, "ok"


def warp_plate(img, corners, target_ratio=440/140):
    """对检测到的角点进行透视变换"""
    ordered = order_points(corners)
    (tl, tr, br, bl) = ordered
    print(f"  Corners: TL({tl[0]:.0f},{tl[1]:.0f}) "
          f"TR({tr[0]:.0f},{tr[1]:.0f}) "
          f"BR({br[0]:.0f},{br[1]:.0f}) "
          f"BL({bl[0]:.0f},{bl[1]:.0f})")

    max_width = max(int(np.linalg.norm(tr - tl)), int(np.linalg.norm(br - bl)))
    max_height = max(int(np.linalg.norm(bl - tl)), int(np.linalg.norm(br - tr)))

    # 保持标准车牌比例（440:140 ≈ 3.14:1）
    calc_height = int(max_width / target_ratio)
    # 如果检测到的高度远超预期，限制在预期高度的1.5倍以内
    # 防止将过多非车牌区域包含进来
    if max_height > calc_height * 1.5:
        final_height = int(calc_height * 1.3)
        print(f"  Height clamped: detected={max_height} → {final_height} (expected ~{calc_height})")
    else:
        final_height = max(max_height, calc_height)
    final_width = max_width

    print(f"  Target: {final_width} x {final_height}")

    dst = np.array([
        [0, 0],
        [final_width - 1, 0],
        [final_width - 1, final_height - 1],
        [0, final_height - 1]
    ], dtype=np.float32)

    M = cv2.getPerspectiveTransform(ordered, dst)
    warped = cv2.warpPerspective(img, M, (final_width, final_height))
    return warped


def rotate_and_extract_plate(img, rect_box, angle_deg):
    """通过仿射旋转提取并校正倾斜的车牌（适用于倾斜特写）"""
    # rect_box 是 minAreaRect 的4个角点
    center = rect_box.mean(axis=0)

    # 标准化角度：
    # OpenCV minAreaRect: angle ∈ [-90, 0)
    # 当 width >= height: angle是长边与水平轴的夹角（接近0=水平，接近-90=垂直）
    # 当 width < height: OpenCV内部交换wh，角度+90，所以angle接近-90或接近0
    # 我们需要实际旋转的角度使车牌水平
    if angle_deg > 45:
        # angle接近90°意味着长边实际是垂直的，需要旋转 angle-90 使其水平
        rotate_angle = angle_deg - 90
    elif angle_deg < -45:
        # angle接近-90°意味着长边接近垂直
        rotate_angle = 90 + angle_deg
    else:
        # angle在[-45, 45]，长边大致水平
        rotate_angle = angle_deg

    # 获取旋转矩阵
    rot_mat = cv2.getRotationMatrix2D(tuple(center), rotate_angle, 1.0)

    # 旋转整张图
    h, w = img.shape[:2]
    cos = abs(rot_mat[0, 0])
    sin = abs(rot_mat[0, 1])
    new_w = int(h * sin + w * cos)
    new_h = int(h * cos + w * sin)
    rot_mat[0, 2] += new_w / 2 - center[0]
    rot_mat[1, 2] += new_h / 2 - center[1]

    rotated = cv2.warpAffine(img, rot_mat, (new_w, new_h),
                             borderMode=cv2.BORDER_CONSTANT,
                             borderValue=(0, 0, 0))

    # 同时旋转角点
    ones = np.ones((4, 1))
    pts_homo = np.hstack([rect_box, ones])
    rotated_pts = (rot_mat @ pts_homo.T).T

    # 从旋转后的图像中裁剪车牌区域
    x_min = max(0, int(rotated_pts[:, 0].min()))
    x_max = min(new_w, int(rotated_pts[:, 0].max()))
    y_min = max(0, int(rotated_pts[:, 1].min()))
    y_max = min(new_h, int(rotated_pts[:, 1].max()))

    if x_max <= x_min or y_max <= y_min:
        return rotated  # 裁剪失败，返回旋转后的全图

    cropped = rotated[y_min:y_max, x_min:x_max]

    # 对裁剪结果做微调透视变换
    local_pts = rotated_pts - [x_min, y_min]
    crop_h, crop_w = cropped.shape[:2]
    dst_w = max(int(np.linalg.norm(local_pts[1] - local_pts[0])),
                int(np.linalg.norm(local_pts[2] - local_pts[3])))
    dst_h = max(int(np.linalg.norm(local_pts[3] - local_pts[0])),
                int(np.linalg.norm(local_pts[2] - local_pts[1])))

    dst = np.array([
        [0, 0], [dst_w - 1, 0],
        [dst_w - 1, dst_h - 1], [0, dst_h - 1]
    ], dtype=np.float32)

    M = cv2.getPerspectiveTransform(local_pts.astype(np.float32), dst)
    warped = cv2.warpPerspective(cropped, M, (dst_w, dst_h))
    return warped


# ============================================================
# 主流程
# ============================================================

# read image (fromfile + imdecode for Chinese paths)
img_array = np.fromfile(input_path, np.uint8)
img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
if img is None:
    print("ERROR: Cannot read image. Check the path.")
    sys.exit(1)

orig = img.copy()
h, w = img.shape[:2]
print(f"Image size: {w} x {h}")

# --- step 1: preprocess ---
gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
blurred = cv2.GaussianBlur(gray, (5, 5), 0)

# 自适应Canny阈值
lo, hi = auto_canny(blurred)
print(f"Auto Canny thresholds: lo={lo}, hi={hi}")
edges = cv2.Canny(blurred, lo, hi)

kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5))
closed = cv2.morphologyEx(edges, cv2.MORPH_CLOSE, kernel)

# --- step 2: multi-strategy detection ---
# 策略优先级：精确四边形 > 旋转矩形 > Hough线 > 宽松搜索 > 颜色检测(终极备用)
corners = None
score = 0
strategy_used = ""
minarea_angle = 0  # minAreaRect返回的旋转角度

# 策略1: 精确四边形检测（边缘法，最精确）
print("\n--- Strategy 1: Exact quadrilateral ---")
corners, score = detect_plate_by_contour(closed, gray, min_area=3000)
if corners is not None:
    valid, reason = validate_plate_region(corners, w, h, "exact_quad")
    if valid:
        strategy_used = "exact_quad"
        print(f"  Found quadrilateral, score={score:.2f}")
    else:
        print(f"  Quadrilateral rejected: {reason}")
        corners = None

# 策略2: 旋转矩形检测
if corners is None:
    print("\n--- Strategy 2: Rotated rectangle ---")
    corners, score, minarea_angle = detect_plate_by_rotated_rect(closed, gray, min_area=2000)
    if corners is not None:
        valid, reason = validate_plate_region(corners, w, h, "rotated_rect", minarea_angle)
        if valid:
            strategy_used = "rotated_rect"
            print(f"  Found rotated rect, score={score:.2f}, angle={minarea_angle:.1f}°")
        else:
            print(f"  Rotated rect rejected: {reason}")
            corners = None

# 策略3: Hough线检测
if corners is None:
    print("\n--- Strategy 3: Hough line detection ---")
    corners, score = detect_plate_by_hough(edges, gray)
    if corners is not None:
        valid, reason = validate_plate_region(corners, w, h, "hough_lines")
        if valid:
            strategy_used = "hough_lines"
            print(f"  Found via Hough lines, score={score:.2f}")
        else:
            print(f"  Hough result rejected: {reason}")
            corners = None

# 策略4: 进一步放宽条件
if corners is None:
    print("\n--- Strategy 4: Relaxed contour search ---")
    # 更激进地闭合边缘
    kernel2 = cv2.getStructuringElement(cv2.MORPH_RECT, (9, 9))
    closed2 = cv2.morphologyEx(edges, cv2.MORPH_CLOSE, kernel2)
    corners, score = detect_plate_by_contour(closed2, gray, min_area=2000)
    if corners is not None:
        valid, reason = validate_plate_region(corners, w, h, "relaxed_contour")
        if valid:
            strategy_used = "relaxed_contour"
            print(f"  Found quadrilateral (relaxed), score={score:.2f}")
        else:
            print(f"  Relaxed quad rejected: {reason}")
            corners = None

    if corners is None:
        corners, score, minarea_angle = detect_plate_by_rotated_rect(closed2, gray, min_area=1500)
        if corners is not None:
            valid, reason = validate_plate_region(corners, w, h, "relaxed_rotated_rect", minarea_angle)
            if valid:
                strategy_used = "relaxed_rotated_rect"
                print(f"  Found rotated rect (relaxed), score={score:.2f}, angle={minarea_angle:.1f}°")
            else:
                print(f"  Relaxed rect rejected: {reason}")
                corners = None

# 策略5: 颜色检测（终极备用，适用于边缘不清晰的蓝色车牌）
if corners is None:
    print("\n--- Strategy 5: Color-based (blue plate fallback) ---")
    corners, score, minarea_angle = detect_plate_by_color(orig, min_area=500)
    if corners is not None:
        valid, reason = validate_plate_region(corners, w, h, "color", minarea_angle)
        if valid:
            strategy_used = "color"
            print(f"  Found blue plate region, score={score:.2f}, angle={minarea_angle:.1f}°")
        else:
            print(f"  Color region rejected: {reason}")
            corners = None

if corners is None:
    print("ERROR: Could not detect a license plate in the image.")
    print("Hint: Ensure the image contains a visible license plate (blue plate recommended).")
    sys.exit(1)

print(f"\nUsing strategy: {strategy_used}")

# --- step 3: 估计角度，必要时预旋转 ---
angle = estimate_plate_angle(corners)
print(f"Estimated plate angle: {angle:.1f}°")

working_img = orig
if abs(angle) > 5:
    print(f"  Angle > 5°, applying pre-rotation of {angle:.1f}°")
    working_img, _, _ = pre_rotate_image(orig, angle)
    # 在旋转后的图像上重新检测（优先使用颜色检测）
    corners2, score2, new_angle = detect_plate_by_color(working_img, min_area=500)
    if corners2 is not None and score2 > score * 0.3:
        print(f"  Re-detected (color) after rotation, score={score2:.2f}")
        corners = corners2
        score = score2
        strategy_used = "color"
        minarea_angle = new_angle
    else:
        # 颜色检测失败，尝试边缘检测
        gray2 = cv2.cvtColor(working_img, cv2.COLOR_BGR2GRAY)
        blurred2 = cv2.GaussianBlur(gray2, (5, 5), 0)
        lo2, hi2 = auto_canny(blurred2)
        edges2 = cv2.Canny(blurred2, lo2, hi2)
        kernel3 = cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5))
        closed3 = cv2.morphologyEx(edges2, cv2.MORPH_CLOSE, kernel3)
        corners2, score2 = detect_plate_by_contour(closed3, gray2, min_area=3000)
        if corners2 is not None and score2 > score * 0.5:
            print(f"  Re-detected (edges) after rotation, score={score2:.2f}")
            corners = corners2
            score = score2
            strategy_used = "exact_quad"
            minarea_angle = 0
        else:
            corners2, score2, new_angle = detect_plate_by_rotated_rect(closed3, gray2, min_area=2000)
            if corners2 is not None:
                print(f"  Re-detected (rotated rect) after rotation, score={score2:.2f}")
                corners = corners2
                score = score2
                strategy_used = "rotated_rect"
                minarea_angle = new_angle
            else:
                print("  Re-detection failed, using original corners on rotated image")
else:
    print("  Angle within tolerance, no pre-rotation needed")

# --- step 4: perspective transform ---
# 对于旋转矩形/颜色策略且minAreaRect角度较大的情况，使用旋转+裁剪方式
if strategy_used in ("rotated_rect", "relaxed_rotated_rect", "color") and abs(minarea_angle) > 8:
    print(f"\n  Using rotation-based extraction (tilted close-up mode, angle={minarea_angle:.1f}°)")
    warped = rotate_and_extract_plate(working_img, corners, minarea_angle)
else:
    warped = warp_plate(working_img, corners)

# 验证输出尺寸合理性
if warped.shape[1] < 50 or warped.shape[0] < 20:
    print(f"  WARNING: Output too small ({warped.shape[1]}x{warped.shape[0]}), trying fallback")
    warped = warp_plate(working_img, corners)

# --- step 5: save ---
output_dir = os.path.dirname(input_path)
output_name = os.path.splitext(os.path.basename(input_path))[0] + '_corrected.png'
output_path = os.path.join(output_dir, output_name)

ok, buf = cv2.imencode('.png', warped)
if ok:
    buf.tofile(output_path)
    print(f"\nSaved: {output_path}")
else:
    print("ERROR: encode failed")
    sys.exit(1)

# also local copy
local = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'plate_corrected.png')
ok2, buf2 = cv2.imencode('.png', warped)
if ok2:
    buf2.tofile(local)
    print(f"Saved: {local}")

# --- step 6: 输出检测信息供MATLAB使用 ---
print(f"\nDetection summary:")
print(f"  Strategy: {strategy_used}")
print(f"  Confidence: {score:.2f}")
print(f"  Plate angle: {angle:.1f}°")
print(f"  Output size: {warped.shape[1]}x{warped.shape[0]}")
