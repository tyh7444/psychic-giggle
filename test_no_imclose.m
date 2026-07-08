fid = fopen('no_imclose_output.txt', 'w');

fprintf(fid, 'Step 1: Loading image...\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%dx%d\n', size(img,1), size(img,2), size(img,3));

fprintf(fid, 'Step 2: Extracting plate...\n');
plate = img(21:116, 49:319, :);
fprintf(fid, 'Plate size: %dx%dx%d\n', size(plate,1), size(plate,2), size(plate,3));

fprintf(fid, 'Step 3: Converting to grayscale...\n');
r = plate(:, :, 1);
g = plate(:, :, 2);
b = plate(:, :, 3);
plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);
fprintf(fid, 'Gray size: %dx%d\n', size(plate_gray,1), size(plate_gray,2));

fprintf(fid, 'Step 4: Binarization...\n');
bw = double(plate_gray) > 120;
fprintf(fid, 'Binary size: %dx%d\n', size(bw,1), size(bw,2));
fprintf(fid, 'Binary mean: %.4f\n', mean(bw(:)));

fprintf(fid, 'Step 5: Connected components...\n');
CC = bwconncomp(bw);
fprintf(fid, 'Connected components: %d\n', CC.NumObjects);

stats = regionprops(CC, 'BoundingBox', 'Area');
fprintf(fid, 'Stats count: %d\n', length(stats));

fclose(fid);
fprintf('Done!\n');
