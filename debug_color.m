img = imread('teacher_photo_corrected.png');
plate_img = img(21:21+96-1, 49:49+271-1, :);
plate_gray = rgb2gray(plate_img);
[plate_h, plate_w] = size(plate_gray);

province_region_w = round(plate_w / 6);
gray_region = plate_gray(:, 1:province_region_w);

imwrite(gray_region, 'debug_province_gray.png');

char_bw = double(gray_region) < mean(double(gray_region(:))) * 0.78;
char_bw = compat('bwareaopen', char_bw, 2);
char_bw = compat('imclose', char_bw, compat('strel', 'rectangle', [1, 2]));
char_bw = compat('bwareaopen', char_bw, 3);

imwrite(char_bw, 'debug_province_bw_before.png');

char_bw_inv = 1 - char_bw;
imwrite(char_bw_inv, 'debug_province_bw_after.png');

fprintf('Original mean: %.4f\n', mean(char_bw(:)));
fprintf('Inverted mean: %.4f\n', mean(char_bw_inv(:)));
fprintf('Sum original: %d\n', sum(char_bw(:)));
fprintf('Sum inverted: %d\n', sum(char_bw_inv(:)));
