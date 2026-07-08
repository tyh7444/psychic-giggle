fid = fopen('debug_current_state.txt', 'w');

img = imread('teacher_photo_corrected.png');
[plate, rect] = plate_locate(img);

r = plate(:, :, 1);
g = plate(:, :, 2);
b = plate(:, :, 3);
plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);
[plate_h, plate_w] = size(plate_gray);

bw = double(plate_gray) > 120;

col_sum = sum(bw, 1);
if max(col_sum) > 0
    col_sum_norm = col_sum / max(col_sum);
else
    col_sum_norm = col_sum;
end

[h, w] = size(bw);
left_edge = 1;
while left_edge <= w && sum(bw(:, left_edge)) > h * 0.8
    left_edge = left_edge + 1;
end
left_edge = max(1, left_edge - 1);

right_edge = w;
while right_edge >= 1 && sum(bw(:, right_edge)) > h * 0.8
    right_edge = right_edge - 1;
end
right_edge = min(w, right_edge + 1);

fprintf(fid, 'Original plate: %dx%d\n', plate_h, plate_w);
fprintf(fid, 'After edge trim: %dx%d (left=%d, right=%d)\n', h, right_edge-left_edge+1, left_edge, right_edge);

bw_trim = bw(:, left_edge:right_edge);
col_sum_trim = sum(bw_trim, 1);
if max(col_sum_trim) > 0
    col_sum_norm_trim = col_sum_trim / max(col_sum_trim);
else
    col_sum_norm_trim = col_sum_trim;
end

threshold = 0.05;
char_cols = col_sum_norm_trim > threshold;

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

fprintf(fid, '\nRegions after trim: %d\n', size(regions, 1));
for i = 1:size(regions, 1)
    fprintf(fid, '  Region %d: cols %d-%d (width=%d)\n', i, regions(i,1), regions(i,2), regions(i,2)-regions(i,1)+1);
    
    char_img = bw_trim(:, regions(i,1):regions(i,2));
    col_sum_c = sum(char_img, 1);
    if max(col_sum_c) > 0
        col_sum_c = col_sum_c / max(col_sum_c);
    end
    
    min_valley = 1;
    split_pos = -1;
    for c = 1:length(col_sum_c)
        if col_sum_c(c) < min_valley
            min_valley = col_sum_c(c);
            split_pos = c;
        end
    end
    
    fprintf(fid, '    Min valley: %.4f at pos %d, white=%d\n', min_valley, split_pos, sum(char_img(:)));
end

fclose(fid);
fprintf('Done!\n');