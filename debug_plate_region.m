fid = fopen('debug_plate_region.txt', 'w');

img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

[plate, rect] = plate_locate(img);
fprintf(fid, 'Plate rect: %s\n', mat2str(rect));
fprintf(fid, 'Plate from locate: %dx%d\n', size(plate,1), size(plate,2));

plate_manual = img(21:116, 49:319, :);
fprintf(fid, 'Plate manual: %dx%d\n', size(plate_manual,1), size(plate_manual,2));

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

fprintf(fid, '\nPlate col sum (key positions):\n');
for c = 1:length(col_sum_norm)
    if col_sum_norm(c) > 0.3
        fprintf(fid, '  col %d: %.2f\n', c, col_sum_norm(c));
    end
end

threshold = 0.05;
char_cols = col_sum_norm > threshold;

regions = [];
in_region = false;
start_col = 1;
for c = 1:length(char_cols)
    if char_cols(c) && ~in_region
        in_region = true;
        start_col = c;
    elseif ~char_cols(c) && in_region
        in_region = false;
        if c - start_col >= 3
            regions = [regions; start_col, c-1];
        end
    end
end
if in_region && length(char_cols) - start_col >= 3
    regions = [regions; start_col, length(char_cols)];
end

fprintf(fid, '\nRegions found: %d\n', size(regions, 1));
for i = 1:size(regions, 1)
    fprintf(fid, '  Region %d: cols %d-%d (width=%d)\n', i, regions(i,1), regions(i,2), regions(i,2)-regions(i,1)+1);
end

fclose(fid);
fprintf('Done!\n');