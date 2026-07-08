fid = fopen('final_output.txt', 'w');

img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

plate = img(21:116, 49:319, :);
fprintf(fid, 'Plate (manual): %dx%d\n', size(plate,1), size(plate,2));

[chars, char_imgs, char_rects] = char_segment_v2(plate);
fprintf(fid, 'Chars found (manual): %d\n', length(chars));

for i = 1:length(chars)
    c = chars{i};
    fprintf(fid, 'Char %d: %dx%d, x=%d, white=%d\n', ...
        i, size(c,1), size(c,2), char_rects(i,1), sum(double(c(:))));
end

fclose(fid);
fprintf('Done!\n');