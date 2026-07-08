fid = fopen('test_output.txt', 'w');

fprintf(fid, 'Loading image...\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

plate = img(21:116, 49:319, :);
fprintf(fid, 'Plate size: %dx%d\n', size(plate,1), size(plate,2));

fprintf(fid, 'Calling char_segment...\n');
[chars, char_imgs, char_rects] = char_segment(plate);
fprintf(fid, 'Done! Chars count: %d\n', length(chars));

fprintf(fid, '\n=== chars after char_segment ===\n');
for i = 1:length(chars)
    c = chars{i};
    fprintf(fid, 'Char %d: %dx%d, white=%d, ratio=%.4f\n', ...
        i, size(c,1), size(c,2), sum(double(c(:))), mean(double(c(:))));
end

fprintf(fid, '\n=== char_rects ===\n');
for i = 1:size(char_rects, 1)
    fprintf(fid, 'Rect %d: x=%d, y=%d, w=%d, h=%d\n', ...
        i, char_rects(i,1), char_rects(i,2), char_rects(i,3), char_rects(i,4));
end

fclose(fid);
fprintf('Output written to test_output.txt\n');
