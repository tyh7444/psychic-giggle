fid = fopen('imclose_debug_output.txt', 'w');

fprintf(fid, 'Step 1: Loading image...\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%dx%d\n', size(img,1), size(img,2), size(img,3));

R = double(img(:,:,1));
G = double(img(:,:,2));
B = double(img(:,:,3));

blue_mask_A = (B > (R + G)) & (B > 50) & (B < 180);
fprintf(fid, 'Blue mask created: %d/%d\n', sum(blue_mask_A(:)), numel(blue_mask_A));

fprintf(fid, 'Step 2: Testing imdilate...\n');
se = ones(5, 5);
tic;
dilated = conv2(double(blue_mask_A), double(se), 'same') > 0;
t = toc;
fprintf(fid, 'imdilate done: %.2f seconds, size %dx%d\n', t, size(dilated,1), size(dilated,2));

fprintf(fid, 'Step 3: Testing imerode...\n');
nz = sum(se(:) > 0);
tic;
eroded = conv2(double(dilated), double(se), 'same') >= nz;
t = toc;
fprintf(fid, 'imerode done: %.2f seconds, size %dx%d\n', t, size(eroded,1), size(eroded,2));

fclose(fid);
fprintf('Done!\n');
