import cv2
import numpy as np

img_array = np.fromfile('teacher_photo.jpg', np.uint8)
img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
print(f'Image size: {img.shape[1]}x{img.shape[0]}')

hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
lower = np.array([100, 43, 46])
upper = np.array([130, 255, 255])
mask = cv2.inRange(hsv, lower, upper)

kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (7, 7))
mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel)

contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
areas = [cv2.contourArea(c) for c in contours]
print(f'Found {len(contours)} blue regions, largest area: {max(areas) if areas else 0}')

if contours:
    max_cnt = max(contours, key=cv2.contourArea)
    rect = cv2.minAreaRect(max_cnt)
    box = cv2.boxPoints(rect)
    print(f'Plate angle (minAreaRect): {rect[2]:.1f} degrees')
    
    box_w = np.linalg.norm(box[0] - box[1])
    box_h = np.linalg.norm(box[1] - box[2])
    if box_w < box_h:
        box_w, box_h = box_h, box_w
    ar = box_w / max(box_h, 1)
    print(f'Plate aspect ratio: {ar:.2f}')
    
    angle = rect[2]
    if angle > 45:
        rotate_angle = angle - 90
    elif angle < -45:
        rotate_angle = 90 + angle
    else:
        rotate_angle = angle
    print(f'Rotation needed: {rotate_angle:.1f} degrees')