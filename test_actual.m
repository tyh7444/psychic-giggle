fid = fopen('actual_output.txt', 'w');

fprintf(fid, 'Loading actual image...\n');
img = imread('微信图片_20260702153322_525_65.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

[plate, rect] = plate_locate(img);
fprintf(fid, 'Plate found: %dx%d\n', size(plate,1), size(plate,2));
fprintf(fid, 'Plate rect: %s\n', mat2str(rect));

fprintf(fid, 'Char segmenting...\n');
[chars, char_imgs, char_rects] = char_segment(plate);
fprintf(fid, 'Chars found: %d\n', length(chars));

for i = 1:length(chars)
    c = chars{i};
    fprintf(fid, 'Char %d: %dx%d, x=%d, white=%d, ratio=%.4f\n', ...
        i, size(c,1), size(c,2), char_rects(i,1), sum(double(c(:))), mean(double(c(:))));
end

fclose(fid);
fprintf('Output written to actual_output.txt\n');