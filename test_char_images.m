fid = fopen('char_images_output.txt', 'w');

fprintf(fid, 'Loading image...\n');
img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);

fprintf(fid, 'Calling char_segment...\n');
[chars, char_imgs, char_rects] = char_segment(plate);
n_chars = length(chars);
fprintf(fid, 'Done! Chars count: %d\n', n_chars);

for i = 1:n_chars
    c = chars{i};
    fprintf(fid, 'Char %d: %dx%d, white=%d, ratio=%.4f\n', ...
        i, size(c,1), size(c,2), sum(double(c(:))), mean(double(c(:))));
    
    char_display = 255 * double(c);
    imwrite(uint8(char_display), sprintf('char_%d.png', i));
end

fprintf(fid, '\n=== char_imgs (normalized) ===\n');
for i = 1:length(char_imgs)
    ci = char_imgs{i};
    fprintf(fid, 'Char_img %d: %dx%d, white=%d\n', ...
        i, size(ci,1), size(ci,2), sum(double(ci(:))));
end

fclose(fid);
fprintf('Done! Char images saved.\n');
