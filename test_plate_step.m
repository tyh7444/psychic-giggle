fid = fopen('plate_step_output.txt', 'w');

fprintf(fid, '=== Step 1: Loading image ===\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%dx%d\n', size(img,1), size(img,2), size(img,3));

[height, width, ~] = size(img);
R = double(img(:,:,1));
G = double(img(:,:,2));
B = double(img(:,:,3));

fprintf(fid, '\n=== Step 2: Blue mask ===\n');
blue_mask_A = (B > (R + G)) & (B > 50) & (B < 180);
blue_mask_B = ((B./(R+G+B+1)) > 0.38) & (B > 90) & (B < 210);
blue_mask_C = (B > R * 1.3) & (B > G * 1.3) & (B > 60) & (B < 200);
blue_mask = blue_mask_A | (blue_mask_B & blue_mask_C);
fprintf(fid, 'Blue pixels: %d\n', sum(blue_mask(:)));

fprintf(fid, '\n=== Step 3: imclose ===\n');
se = ones(5, 5);
dilated = conv2(double(blue_mask), double(se), 'same') > 0;
eroded = conv2(double(dilated), double(se), 'same') >= sum(se(:));
blue_mask_closed = eroded;
fprintf(fid, 'Closed: %d pixels\n', sum(blue_mask_closed(:)));

fprintf(fid, '\n=== Step 4: bwareaopen ===\n');
min_area = max(100, min(round(height*width*0.0008), 800));
fprintf(fid, 'Min area: %d\n', min_area);

try
    CC = bwconncomp_custom(blue_mask_closed);
    fprintf(fid, 'Connected components: %d\n', CC.NumObjects);
    
    blue_mask_clean = false(size(blue_mask_closed));
    for i = 1:CC.NumObjects
        if length(CC.PixelIdxList{i}) >= min_area
            blue_mask_clean(CC.PixelIdxList{i}) = true;
        end
    end
    fprintf(fid, 'Cleaned: %d pixels\n', sum(blue_mask_clean(:)));
catch err
    fprintf(fid, 'bwareaopen error: %s\n', err.message);
end

fprintf(fid, '\n=== Step 5: Row scan ===\n');
row_blue_count = sum(blue_mask_clean, 2);
fprintf(fid, 'Max row blue: %d\n', max(row_blue_count));
T = max(row_blue_count) * 0.15;
valid_rows = find(row_blue_count > T);
fprintf(fid, 'Valid rows: %d\n', length(valid_rows));

fprintf(fid, '\n=== Step 6: Find regions ===\n');
[row_regions, num_regions] = find_continuous_regions(valid_rows);
fprintf(fid, 'Regions: %d\n', num_regions);

fclose(fid);
fprintf('Done!\n');
