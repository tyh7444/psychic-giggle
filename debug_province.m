disp('Starting debug...');

img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);
plate_gray = compat('rgb2gray', plate);

disp(['Plate size: ', num2str(size(plate_gray))]);
disp(['Plate mean: ', num2str(mean(double(plate_gray(:))))]);

province_region = plate_gray(:, 1:round(size(plate_gray,2)/5));
disp(['Province region size: ', num2str(size(province_region))]);
disp(['Province region mean: ', num2str(mean(double(province_region(:))))]);

level = compat('graythresh', province_region);
char_bw = compat('im2bw', province_region, level);
disp(['Otsu binary: white_ratio=', num2str(mean(double(char_bw(:))))]);

imwrite(char_bw, 'province_otsu.png');
disp('Saved province_otsu.png');

disp('Done!');
