fid = fopen('debug_output.txt', 'w');

img = imread('teacher_photo_corrected.png');
plate = img(21:116, 49:319, :);
[plate_h, plate_w] = size(plate(:, :, 1));

fprintf(fid, 'Plate size: %dx%d\n', plate_h, plate_w);

r = plate(:, :, 1);
g = plate(:, :, 2);
b = plate(:, :, 3);
plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);

bw = double(plate_gray) > 120;

col_sum = sum(bw, 1);
fprintf(fid, '\n=== col_sum ===\n');
fprintf(fid, '%s\n', mat2str(col_sum));

if max(col_sum) > 0
    col_sum_norm = col_sum / max(col_sum);
else
    col_sum_norm = col_sum;
end

fprintf(fid, '\n=== col_sum_norm ===\n');
fprintf(fid, '%s\n', mat2str(col_sum_norm));

threshold = 0.05;
char_cols = col_sum_norm > threshold;

fprintf(fid, '\n=== char_cols ===\n');
fprintf(fid, '%s\n', mat2str(char_cols));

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
            fprintf(fid, 'Region found: %d-%d (w=%d)\n', start_col, c-1, c-start_col);
        end
    end
end

if in_region && plate_w - start_col >= 3
    regions = [regions; start_col, plate_w];
    fprintf(fid, 'Region found: %d-%d (w=%d)\n', start_col, plate_w, plate_w-start_col+1);
end

fprintf(fid, '\n=== regions ===\n');
fprintf(fid, '%s\n', mat2str(regions));

fclose(fid);
fprintf('Debug info written to debug_output.txt\n');