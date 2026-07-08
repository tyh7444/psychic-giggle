disp('Step 1: Loading image...');
img = imread('teacher_photo_corrected.png');
disp(['Image size: ', num2str(size(img))]);

disp('Step 2: Extracting plate...');
plate = img(21:116, 49:319, :);
disp(['Plate size: ', num2str(size(plate))]);

disp('Step 3: Converting to grayscale...');
plate_gray = rgb2gray(plate);
disp(['Gray size: ', num2str(size(plate_gray))]);

disp('Step 4: Enhancing...');
plate_enhanced = histeq(plate_gray);
disp('Enhancement done');

disp('Step 5: Denoising...');
plate_denoised = medfilt2(plate_enhanced, [3 3]);
disp('Denoising done');

disp('Step 6: Binarization...');
level = graythresh(plate_denoised);
disp(['Threshold: ', num2str(level)]);
bw = im2bw(plate_denoised, level);
disp(['Binary mean: ', num2str(mean(bw(:)))]);

if mean(bw(:)) > 0.5
    bw = ~bw;
end

disp('Step 7: Morphological operations...');
bw = bwareaopen(bw, 8);
bw = imclose(bw, strel('rectangle', [1, 3]));
disp('Morphological operations done');

disp('Step 8: Connected components...');
CC = bwconncomp(bw);
disp(['Connected components: ', num2str(CC.NumObjects)]);

stats = regionprops(CC, 'BoundingBox', 'Area');
disp(['Stats count: ', num2str(length(stats))]);

disp('Done!');
