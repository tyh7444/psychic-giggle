fid = fopen('plate_debug2_output.txt', 'w');

fprintf(fid, 'Step 1: Loading image...\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%dx%d\n', size(img,1), size(img,2), size(img,3));

[height, width, ~] = size(img);
R = double(img(:,:,1));
G = double(img(:,:,2));
B = double(img(:,:,3));

fprintf(fid, 'Step 2: Creating blue masks...\n');
blue_mask_A = (B > (R + G)) & (B > 50) & (B < 180);
fprintf(fid, 'Mask A: %d/%d\n', sum(blue_mask_A(:)), numel(blue_mask_A));

total_RGB = R + G + B + 1;
blue_ratio = B ./ total_RGB;
blue_mask_B = (blue_ratio > 0.38) & (B > 90) & (B < 210);
fprintf(fid, 'Mask B: %d/%d\n', sum(blue_mask_B(:)), numel(blue_mask_B));

blue_mask_C = (B > R * 1.3) & (B > G * 1.3) & (B > 60) & (B < 200);
fprintf(fid, 'Mask C: %d/%d\n', sum(blue_mask_C(:)), numel(blue_mask_C));

blue_mask = blue_mask_A | (blue_mask_B & blue_mask_C);
fprintf(fid, 'Combined mask: %d/%d\n', sum(blue_mask(:)), numel(blue_mask));

fprintf(fid, 'Step 3: imclose...\n');
se = ones(5, 5);
blue_mask_closed = imclose_custom(blue_mask, se);
fprintf(fid, 'imclose done: %d/%d\n', sum(blue_mask_closed(:)), numel(blue_mask_closed));

fprintf(fid, 'Step 4: bwareaopen...\n');
min_blue_area = round(height * width * 0.0008);
min_blue_area = max(100, min(min_blue_area, 800));
blue_mask_clean = bwareaopen_custom(blue_mask_closed, min_blue_area);
fprintf(fid, 'bwareaopen done: %d/%d\n', sum(blue_mask_clean(:)), numel(blue_mask_clean));

fprintf(fid, 'Step 5: Row scan...\n');
row_blue_count = sum(blue_mask_clean, 2);
fprintf(fid, 'Row blue count: %d rows\n', length(row_blue_count));

T = max(row_blue_count) * 0.15;
fprintf(fid, 'T = %.4f\n', T);

valid_rows = find(row_blue_count > T);
fprintf(fid, 'Valid rows: %d\n', length(valid_rows));

fprintf(fid, 'Step 6: Find continuous regions...\n');
[row_regions, num_regions] = find_continuous_regions(valid_rows);
fprintf(fid, 'Regions: %d\n', num_regions);

fprintf(fid, 'Step 7: Find best region...\n');
max_blue = 0;
best_region = 1;
for i = 1:num_regions
    region_blue = sum(row_blue_count(row_regions{i}));
    fprintf(fid, 'Region %d: %d blue pixels\n', i, region_blue);
    if region_blue > max_blue
        max_blue = region_blue;
        best_region = i;
    end
end

fprintf(fid, 'Best region: %d\n', best_region);

fclose(fid);
fprintf('Done!\n');
