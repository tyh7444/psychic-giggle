import cv2
import numpy as np
import math

img_array = np.fromfile('teacher_photo.jpg', np.uint8)
img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
print(f'Image size: {img.shape[1]}x{img.shape[0]}')

gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
blurred = cv2.GaussianBlur(gray, (5, 5), 0)
edges = cv2.Canny(blurred, 50, 150)

lines = cv2.HoughLinesP(edges, 1, np.pi / 180, threshold=30,
                        minLineLength=50, maxLineGap=20)

if lines is not None:
    lines = lines.reshape(-1, 4)
    print(f'Found {len(lines)} lines')
    
    horizontal_angles = []
    for x1, y1, x2, y2 in lines:
        angle = math.atan2(y2 - y1, x2 - x1) * 180 / np.pi
        if angle < 0:
            angle += 180
        horizontal_angles.append(angle)
    
    if horizontal_angles:
        horizontal_angles = np.array(horizontal_angles)
        print(f'All angles: {horizontal_angles[:10].round(1)}')
        
        near_zero = horizontal_angles[(horizontal_angles < 15) | (horizontal_angles > 165)]
        near_90 = horizontal_angles[(horizontal_angles > 75) & (horizontal_angles < 105)]
        
        print(f'Angles near 0/180: {near_zero.round(1)}')
        print(f'Angles near 90: {near_90.round(1)}')
        
        if len(near_zero) > 0:
            avg_angle = near_zero.mean()
            if avg_angle > 170:
                avg_angle -= 180
            print(f'\nAverage horizontal angle: {avg_angle:.2f} degrees')
            print(f'Recommended rotation: {-avg_angle:.2f} degrees')

kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (7, 7))
mask_closed = cv2.morphologyEx(edges, cv2.MORPH_CLOSE, kernel)
contours, _ = cv2.findContours(mask_closed, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)

plate_like = []
for cnt in contours:
    area = cv2.contourArea(cnt)
    if area < 10000:
        continue
    rect = cv2.minAreaRect(cnt)
    box = cv2.boxPoints(rect)
    box_w = np.linalg.norm(box[0] - box[1])
    box_h = np.linalg.norm(box[1] - box[2])
    if box_w < box_h:
        box_w, box_h = box_h, box_w
    ar = box_w / max(box_h, 1)
    if 1.5 < ar < 5:
        plate_like.append((area, ar, rect[2]))

if plate_like:
    plate_like.sort(key=lambda x: x[0], reverse=True)
    print(f'\nPlate-like regions:')
    for area, ar, angle in plate_like[:3]:
        print(f'  Area: {area:.0f}, AR: {ar:.2f}, Angle: {angle:.1f}°')