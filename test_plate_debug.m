fid = fopen('plate_debug_output.txt', 'w');

fprintf(fid, 'Step 1: Loading image...\n');
img = imread('微信图片_20260702153322_526_65.png');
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

fprintf(fid, 'Step 3: Testing compat functions...\n');

try
    se = compat('strel', 'rectangle', [5, 5]);
    fprintf(fid, 'strel done: %dx%d\n', size(se,1), size(se,2));
catch err
    fprintf(fid, 'strel error: %s\n', err.message);
end

try
    blue_mask_closed = compat('imclose', blue_mask, ones(5,5));
    fprintf(fid, 'imclose done: %d/%d\n', sum(blue_mask_closed(:)), numel(blue_mask_closed));
catch err
    fprintf(fid, 'imclose error: %s\n', err.message);
end

try
    blue_mask_clean = compat('bwareaopen', blue_mask, 100);
    fprintf(fid, 'bwareaopen done: %d/%d\n', sum(blue_mask_clean(:)), numel(blue_mask_clean));
catch err
    fprintf(fid, 'bwareaopen error: %s\n', err.message);
end

fclose(fid);
fprintf('Done!\n');
