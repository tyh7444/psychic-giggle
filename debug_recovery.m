fid = fopen('debug_recovery_output.txt', 'w');

img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);

plate_gray = compat('rgb2gray', plate);
plate_enhanced = clahe_enhance(plate_gray);

se_h_close = compat('strel', 'rectangle', [1, 5]);
se_v_open = compat('strel', 'rectangle', [3, 1]);
plate_enhanced = compat('imclose', plate_enhanced, se_h_close);
plate_enhanced = compat('imopen', plate_enhanced, se_v_open);

plate_denoised = compat('medfilt2', plate_enhanced, [3 3]);

[plate_h, plate_w] = size(plate_gray);
fprintf(fid, 'Plate: %dx%d\n', plate_h, plate_w);

% Test first character recovery
province_region_w = round(plate_w / 6);
province_region_x1 = 1;
province_region_x2 = min(province_region_w, plate_w);
fprintf(fid, 'Province region: %d to %d (width=%d)\n', province_region_x1, province_region_x2, province_region_x2 - province_region_x1 + 1);

gray_region = plate_denoised(:, province_region_x1:province_region_x2);
[rh, rw] = size(gray_region);
fprintf(fid, 'Gray region: %dx%d, mean=%.2f, std=%.2f\n', rh, rw, mean(double(gray_region(:))), std(double(gray_region(:))));

edge_region = compat('edge', gray_region, 'sobel');
col_proj = sum(double(edge_region), 1);
edge_cols = find(col_proj > 0);
fprintf(fid, 'Edge columns: %d (total columns=%d)\n', length(edge_cols), rw);
if ~isempty(edge_cols)
    fprintf(fid, 'Edge cols range: %d to %d\n', min(edge_cols), max(edge_cols));
end

% Test binarization
char_bw = double(gray_region) > mean(double(gray_region(:))) * 0.75;
char_bw = compat('bwareaopen', char_bw, 2);
char_bw = compat('imclose', char_bw, compat('strel', 'rectangle', [1, 3]));
fprintf(fid, 'Binary: white_ratio=%.4f, sum=%d\n', mean(double(char_bw(:))), sum(double(char_bw(:))));

CC_region = compat('bwconncomp', char_bw);
fprintf(fid, 'Connected components: %d\n', CC_region.NumObjects);
if CC_region.NumObjects > 0
    stats_region = compat('regionprops', CC_region, 'BoundingBox', 'Area');
    for i = 1:CC_region.NumObjects
        bb = stats_region(i).BoundingBox;
        fprintf(fid, '  CC %d: bbox=[%.1f,%.1f,%.1f,%.1f], area=%d\n', ...
            i, bb(1), bb(2), bb(3), bb(4), stats_region(i).Area);
    end
end

fclose(fid);
fprintf('Output written to debug_recovery_output.txt\n');
