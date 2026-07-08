fid = fopen('debug_bw_output.txt', 'w');

img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);

plate_gray = compat('rgb2gray', plate);
plate_denoised = compat('medfilt2', plate_gray, [3 3]);

gray_mean = mean(double(plate_denoised(:)));
gray_std = std(double(plate_denoised(:)));
fprintf(fid, 'Plate: %dx%d, gray_mean=%.2f, gray_std=%.2f\n', ...
    size(plate_denoised,1), size(plate_denoised,2), gray_mean, gray_std);

% --- 策略1：Otsu ---
bw1 = compat('im2bw', plate_denoised, compat('graythresh', plate_denoised));
bw1 = compat('bwareaopen', bw1, 8);
bw1 = compat('imclose', bw1, compat('strel', 'rectangle', [1, 3]));
wp1 = mean(bw1(:)) * 100;
CC1 = compat('bwconncomp', bw1);
fprintf(fid, 'Strategy 1 (Otsu): white=%.2f%%, objects=%d\n', wp1, CC1.NumObjects);

% --- 策略2：局部自适应阈值 ---
win_size = max(9, min(31, round(size(plate_denoised,2) * 0.08)));
win_size = win_size + mod(win_size+1, 2);
bw2 = compat('adaptthresh', plate_denoised, 0.4, 'NeighborhoodSize', [win_size win_size], 'Offset', 0.05);
bw2 = ~bw2;
bw2 = compat('bwareaopen', bw2, 8);
bw2 = compat('imclose', bw2, compat('strel', 'rectangle', [1, 3]));
wp2 = mean(bw2(:)) * 100;
CC2 = compat('bwconncomp', bw2);
fprintf(fid, 'Strategy 2 (Adaptive): white=%.2f%%, objects=%d\n', wp2, CC2.NumObjects);

% --- 策略3：高固定阈值 ---
high_thresh = max(90, min(180, gray_mean + 0.7 * gray_std));
bw3 = double(plate_denoised) > high_thresh;
if mean(bw3(:)) < 0.03
    high_thresh = max(70, gray_mean + 0.4 * gray_std);
    bw3 = double(plate_denoised) > high_thresh;
end
bw3 = compat('bwareaopen', bw3, 8);
bw3 = compat('imclose', bw3, compat('strel', 'rectangle', [1, 3]));
wp3 = mean(bw3(:)) * 100;
CC3 = compat('bwconncomp', bw3);
fprintf(fid, 'Strategy 3 (High thresh): white=%.2f%%, objects=%d, thresh=%.2f\n', wp3, CC3.NumObjects, high_thresh);

% --- 策略5：低阈值二值化 ---
bw5 = double(plate_denoised) > gray_mean * 0.7;
bw5 = compat('bwareaopen', bw5, 3);
bw5 = compat('imclose', bw5, compat('strel', 'rectangle', [1, 3]));
wp5 = mean(bw5(:)) * 100;
CC5 = compat('bwconncomp', bw5);
fprintf(fid, 'Strategy 5 (Low thresh): white=%.2f%%, objects=%d\n', wp5, CC5.NumObjects);

% Check leftmost region for "川" character
left_region = plate_denoised(:, 1:round(size(plate_denoised,2)/6));
fprintf(fid, '\nLeft region (川): %dx%d\n', size(left_region,1), size(left_region,2));
fprintf(fid, 'Left region mean=%.2f, max=%.2f, min=%.2f\n', ...
    mean(double(left_region(:))), max(double(left_region(:))), min(double(left_region(:))));

edge_region = compat('edge', left_region, 'sobel');
col_proj = sum(double(edge_region), 1);
fprintf(fid, 'Edge columns: %d, sum=%.2f\n', length(find(col_proj > 0)), sum(col_proj));

fclose(fid);
fprintf('Debug output saved to debug_bw_output.txt\n');
