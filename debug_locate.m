fid = fopen('debug_locate.txt', 'w');

img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

[plate, rect] = plate_locate(img);
fprintf(fid, 'Plate rect: %s\n', mat2str(rect));
fprintf(fid, 'Plate size: %dx%d\n', size(plate,1), size(plate,2));

[plate_straight, angle] = plate_straighten(plate);
fprintf(fid, 'After straighten: %dx%d, angle=%.1f\n', size(plate_straight,1), size(plate_straight,2), angle);

r = plate(:, :, 1);
g = plate(:, :, 2);
b = plate(:, :, 3);
plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);

bw = double(plate_gray) > 120;
col_sum = sum(bw, 1);
if max(col_sum) > 0
    col_sum_norm = col_sum / max(col_sum);
else
    col_sum_norm = col_sum;
end

fprintf(fid, '\nCol sum of plate (first 30): %s\n', mat2str(col_sum(1:30)));
fprintf(fid, 'Col sum of plate (last 30): %s\n', mat2str(col_sum(end-29:end)));
fprintf(fid, '\nCol sum peaks (> 0.5):\n');
for c = 1:length(col_sum_norm)
    if col_sum_norm(c) > 0.5
        fprintf(fid, '  col %d: %.2f\n', c, col_sum_norm(c));
    end
end

fclose(fid);
fprintf('Done!\n');