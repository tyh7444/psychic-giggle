fid = fopen('debug_char6.txt', 'w');

img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);
[plate_h, plate_w] = size(plate(:, :, 1));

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

threshold = 0.05;
char_cols = col_sum_norm > threshold;

regions = [];
in_region = false;
start_col = 1;

for c = 1:plate_w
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

if in_region && plate_w - start_col >= 3
    regions = [regions; start_col, plate_w];
end

fprintf(fid, 'Regions: %s\n', mat2str(regions));

char_img = bw(:, 178:202);
fprintf(fid, '\nChar 6 region (178-202): %dx%d\n', size(char_img,1), size(char_img,2));

col_sum_c = sum(char_img, 1);
if max(col_sum_c) > 0
    col_sum_c_norm = col_sum_c / max(col_sum_c);
else
    col_sum_c_norm = col_sum_c;
end

fprintf(fid, '\nCol sum for char 6:\n');
fprintf(fid, '%s\n', mat2str(col_sum_c));
fprintf(fid, '\nNormalized col sum:\n');
fprintf(fid, '%s\n', mat2str(col_sum_c_norm));

min_valley = 1;
split_pos = -1;
for c = 1:length(col_sum_c_norm)
    if col_sum_c_norm(c) < min_valley
        min_valley = col_sum_c_norm(c);
        split_pos = c;
    end
end
fprintf(fid, '\nMin valley: %.4f at position %d\n', min_valley, split_pos);

fclose(fid);
fprintf('Done!\n');