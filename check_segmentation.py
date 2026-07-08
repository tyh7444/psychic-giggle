import cv2
import numpy as np

img_array = np.fromfile('char_segmentation_display.png', np.uint8)
img = cv2.imdecode(img_array, cv2.IMREAD_COLOR)
print(f"Display image size: {img.shape[1]}x{img.shape[0]}")

chars = []
for i in range(1, 8):
    fname = f'segmented_chars/char_{i:02d}.png'
    char_array = np.fromfile(fname, np.uint8)
    char_img = cv2.imdecode(char_array, cv2.IMREAD_GRAYSCALE)
    if char_img is not None:
        print(f"  char_{i:02d}.png: {char_img.shape[1]}x{char_img.shape[0]}, avg={char_img.mean():.0f}")
        chars.append(char_img)
    else:
        print(f"  char_{i:02d}.png: NOT FOUND")

print("\n分割的7个字符应该是：川 A · 8 H 4 5 8")
print("注意：分隔符·会被过滤掉，所以最终应该得到7个有效字符")

plate_array = np.fromfile('plate_corrected.png', np.uint8)
plate_img = cv2.imdecode(plate_array, cv2.IMREAD_COLOR)
print(f"\n校正后车牌尺寸: {plate_img.shape[1]}x{plate_img.shape[0]}")