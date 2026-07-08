fid = fopen('test_char_segment_output.txt', 'w');

img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);
fprintf(fid, 'Plate: %dx%d\n', size(plate,1), size(plate,2));

plate_gray = compat('rgb2gray', plate);
plate_enhanced = clahe_enhance(plate_gray);
fprintf(fid, 'Plate enhanced: mean=%.2f, std=%.2f\n', ...
    mean(double(plate_enhanced(:))), std(double(plate_enhanced(:))));

se_h_close = compat('strel', 'rectangle', [1, 5]);
se_v_open = compat('strel', 'rectangle', [3, 1]);
plate_enhanced = compat('imclose', plate_enhanced, se_h_close);
plate_enhanced = compat('imopen', plate_enhanced, se_v_open);

plate_denoised = compat('medfilt2', plate_enhanced, [3 3]);
fprintf(fid, 'Plate denoised: mean=%.2f, std=%.2f\n', ...
    mean(double(plate_denoised(:))), std(double(plate_denoised(:))));

gray_mean = mean(double(plate_denoised(:)));
gray_std = std(double(plate_denoised(:)));

% --- 策略1：Otsu ---
bw1 = compat('im2bw', plate_denoised, compat('graythresh', plate_denoised));
if mean(bw1(:)) > 0.5
    bw1 = ~bw1;
end
bw1 = compat('bwareaopen', bw1, 8);
bw1 = compat('imclose', bw1, compat('strel', 'rectangle', [1, 3]));
wp1 = mean(bw1(:)) * 100;
CC1 = compat('bwconncomp', bw1);
fprintf(fid, 'Strategy 1 (Otsu): white=%.2f%%, objects=%d\n', wp1, CC1.NumObjects);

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

% Test extract_chars_cc
fprintf(fid, '\n=== Testing extract_chars_cc ===\n');
[chars1, rects1] = extract_chars_cc(bw1, size(plate_denoised,1), size(plate_denoised,2));
fprintf(fid, 'From bw1: %d chars\n', length(chars1));
for i = 1:length(chars1)
    fprintf(fid, '  Char %d: %dx%d, white=%d, ratio=%.4f, rect=[%d,%d,%d,%d]\n', ...
        i, size(chars1{i},1), size(chars1{i},2), sum(double(chars1{i}(:))), ...
        mean(double(chars1{i}(:))), rects1(i,1), rects1(i,2), rects1(i,3), rects1(i,4));
end

[chars3, rects3] = extract_chars_cc(bw3, size(plate_denoised,1), size(plate_denoised,2));
fprintf(fid, 'From bw3: %d chars\n', length(chars3));

[chars5, rects5] = extract_chars_cc(bw5, size(plate_denoised,1), size(plate_denoised,2));
fprintf(fid, 'From bw5: %d chars\n', length(chars5));

fclose(fid);
fprintf('Output written to test_char_segment_output.txt\n');
