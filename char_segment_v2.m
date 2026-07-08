function [chars, char_imgs, char_rects] = char_segment_v2(plate_img)
if size(plate_img, 3) == 3
    r = plate_img(:, :, 1);
    g = plate_img(:, :, 2);
    b = plate_img(:, :, 3);
    plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);
else
    plate_gray = plate_img;
end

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
while left_edge <= w && sum(bw(:, left_edge)) > h * 0.95
    left_edge = left_edge + 1;
end
left_edge = max(1, left_edge - 1);

right_edge = w;
while right_edge >= 1 && sum(bw(:, right_edge)) > h * 0.95
    right_edge = right_edge - 1;
end
right_edge = min(w, right_edge + 1);

bw = bw(:, left_edge:right_edge);
plate_w = right_edge - left_edge + 1;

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

chars = {};
char_rects = [];

for i = 1:size(regions, 1)
    start_col = regions(i, 1);
    end_col = regions(i, 2);
    
    region_bw = bw(:, start_col:end_col);
    row_sum = sum(region_bw, 2);
    
    if max(row_sum) > 0
        row_sum_norm = row_sum / max(row_sum);
    else
        row_sum_norm = row_sum;
    end
    
    row_mask = row_sum_norm > 0.08;
    
    rows = find(row_mask);
    if isempty(rows)
        continue;
    end
    
    start_row = max(1, rows(1) - 1);
    end_row = min(plate_h, rows(end) + 1);
    
    char_img = bw(start_row:end_row, start_col:end_col);
    char_h = end_row - start_row + 1;
    char_w = end_col - start_col + 1;
    
    if char_h < plate_h * 0.3 || char_h > plate_h * 0.9 || char_w < plate_w * 0.02
        continue;
    end
    
    chars{end+1} = char_img;
    char_rects(end+1, :) = [start_col, start_row, char_w, char_h];
end

n_chars = length(chars);

if n_chars == 0
    char_imgs = {};
    return;
end

expected_char_w = plate_w / 7;

for iter = 1:5
    max_width = 0;
    max_idx = -1;
    
    for i = 1:n_chars
        if char_rects(i, 3) > max_width
            max_width = char_rects(i, 3);
            max_idx = i;
        end
    end
    
    if max_idx <= 0 || max_width <= expected_char_w * 0.9 || n_chars >= 10
        break;
    end
    
    char_img = chars{max_idx};
    [ch_h, ch_w] = size(char_img);
    
    col_sum_c = sum(char_img, 1);
    if max(col_sum_c) > 0
        col_sum_c = col_sum_c / max(col_sum_c);
    end
    
    min_valley = 1;
    split_pos = -1;
    
    for c = 1:ch_w
        if col_sum_c(c) < min_valley
            min_valley = col_sum_c(c);
            split_pos = c;
        end
    end
    
    valid_split = false;
    
    if split_pos > 0 && split_pos < ch_w && split_pos > ch_w*0.2 && split_pos < ch_w*0.8
        char1 = char_img(:, 1:split_pos);
        char2 = char_img(:, split_pos+1:end);
        
        if sum(char1(:)) > 5 && sum(char2(:)) > 5 && ...
           size(char1, 2) > 3 && size(char2, 2) > 3
           
            chars{max_idx} = char1;
            char_rects(max_idx, 3) = split_pos;
            
            chars{end+1} = char2;
            char_rects(end+1, :) = [char_rects(max_idx, 1) + split_pos, char_rects(max_idx, 2), ch_w - split_pos, char_rects(max_idx, 4)];
            
            [~, sort_idx] = sort(char_rects(:, 1));
            chars = chars(sort_idx);
            char_rects = char_rects(sort_idx, :);
            
            n_chars = length(chars);
            valid_split = true;
        end
    end
    
    if ~valid_split && max_width > expected_char_w * 1.2
        for try_ratio = 0.45:0.02:0.55
            forced_split = round(ch_w * try_ratio);
            if forced_split < 4 || forced_split > ch_w - 4
                continue;
            end
            
            char1 = char_img(:, 1:forced_split);
            char2 = char_img(:, forced_split+1:end);
            
            if sum(char1(:)) > 5 && sum(char2(:)) > 5
                chars{max_idx} = char1;
                char_rects(max_idx, 3) = forced_split;
                
                chars{end+1} = char2;
                char_rects(end+1, :) = [char_rects(max_idx, 1) + forced_split, char_rects(max_idx, 2), ch_w - forced_split, char_rects(max_idx, 4)];
                
                [~, sort_idx] = sort(char_rects(:, 1));
                chars = chars(sort_idx);
                char_rects = char_rects(sort_idx, :);
                
                n_chars = length(chars);
                valid_split = true;
                break;
            end
        end
    end
    
    if ~valid_split
        break;
    end
end

min_valid_w = expected_char_w * 0.25;
min_valid_h = plate_h * 0.3;

valid_indices = [];
for i = 1:length(chars)
    w = char_rects(i, 3);
    h = char_rects(i, 4);
    
    if w >= min_valid_w && h >= min_valid_h && h <= plate_h * 0.9
        valid_indices = [valid_indices, i];
    end
end

if ~isempty(valid_indices)
    chars = chars(valid_indices);
    char_rects = char_rects(valid_indices, :);
end

n_chars = length(chars);

if n_chars == 7
    total_w = sum(char_rects(:, 3));
    avg_w = total_w / 7;
    
    for i = 1:7
        if char_rects(i, 3) > avg_w * 1.3
            char_img = chars{i};
            [ch_h, ch_w] = size(char_img);
            
            col_sum_c = sum(char_img, 1);
            if max(col_sum_c) > 0
                col_sum_c = col_sum_c / max(col_sum_c);
            end
            
            min_valley = 1;
            split_pos = -1;
            
            for c = 1:ch_w
                if col_sum_c(c) < min_valley
                    min_valley = col_sum_c(c);
                    split_pos = c;
                end
            end
            
            if split_pos > 0 && split_pos < ch_w
                char1 = char_img(:, 1:split_pos);
                char2 = char_img(:, split_pos+1:end);
                
                if sum(char1(:)) > 5 && sum(char2(:)) > 5
                    chars{i} = char1;
                    char_rects(i, 3) = split_pos;
                    
                    chars{end+1} = char2;
                    char_rects(end+1, :) = [char_rects(i, 1) + split_pos, char_rects(i, 2), ch_w - split_pos, char_rects(i, 4)];
                    
                    n_chars = length(chars);
                    break;
                end
            else
                forced_split = round(ch_w * 0.5);
                char1 = char_img(:, 1:forced_split);
                char2 = char_img(:, forced_split+1:end);
                
                if sum(char1(:)) > 5 && sum(char2(:)) > 5
                    chars{i} = char1;
                    char_rects(i, 3) = forced_split;
                    
                    chars{end+1} = char2;
                    char_rects(end+1, :) = [char_rects(i, 1) + forced_split, char_rects(i, 2), ch_w - forced_split, char_rects(i, 4)];
                    
                    n_chars = length(chars);
                    break;
                end
            end
        end
    end
end

if n_chars > 7
    [~, sort_idx] = sort(char_rects(:, 1));
    chars = chars(sort_idx);
    char_rects = char_rects(sort_idx, :);
    
    widths = char_rects(:, 3);
    avg_w = mean(widths);
    
    delete_indices = [];
    for i = 1:n_chars
        if char_rects(i, 3) < avg_w * 0.3
            delete_indices = [delete_indices, i];
        end
    end
    
    if ~isempty(delete_indices)
        chars = chars(setdiff(1:n_chars, delete_indices));
        char_rects = char_rects(setdiff(1:n_chars, delete_indices), :);
        n_chars = length(chars);
    end
    
    if n_chars > 7
        gaps = [];
        for i = 2:n_chars
            gaps = [gaps, char_rects(i, 1) - (char_rects(i-1, 1) + char_rects(i-1, 3))];
        end
        
        for j = 1:n_chars-7
            [min_gap, min_idx] = min(gaps);
            
            if char_rects(min_idx, 3) < char_rects(min_idx+1, 3)
                idx_to_remove = min_idx;
            else
                idx_to_remove = min_idx+1;
            end
            
            chars = chars(setdiff(1:n_chars, idx_to_remove));
            char_rects = char_rects(setdiff(1:n_chars, idx_to_remove), :);
            n_chars = n_chars - 1;
            
            gaps = [];
            for i = 2:n_chars
                gaps = [gaps, char_rects(i, 1) - (char_rects(i-1, 1) + char_rects(i-1, 3))];
            end
        end
    end
end

n_chars = length(chars);

for i = 1:n_chars
    if ~isempty(chars{i}) && any(chars{i}(:))
        char_bw = logical(chars{i});
        ratio = mean(double(char_bw(:)));
        
        if ratio > 0.6
            char_bw = logical(1 - char_bw);
        end
        
        chars{i} = char_bw;
    end
end

norm_h = 42;
norm_w = 24;
char_imgs = cell(1, n_chars);

for i = 1:n_chars
    char_img = chars{i};
    [h_char, w_char] = size(char_img);
    
    if h_char > 0 && w_char > 0
        char_norm = resize_2d(double(char_img), [norm_h, norm_w]);
        char_norm = char_norm > 0.5;
        
        char_imgs{i} = logical(char_norm);
    end
end
end

function out = resize_2d(img, target_size)
[h, w] = size(img);
new_h = target_size(1);
new_w = target_size(2);

[x_old, y_old] = meshgrid(...
    linspace(1, w, new_w), ...
    linspace(1, h, new_h));

x1 = max(1, min(w, floor(x_old)));
x2 = max(1, min(w, ceil(x_old)));
y1 = max(1, min(h, floor(y_old)));
y2 = max(1, min(h, ceil(y_old)));

fx = x_old - x1;
fy = y_old - y1;

idx = @(r,c) sub2ind([h,w], r, c);

out = (1-fx).*(1-fy).*img(idx(y1, x1)) + ...
      fx.*(1-fy).*img(idx(y1, x2)) + ...
      (1-fx).*fy.*img(idx(y2, x1)) + ...
      fx.*fy.*img(idx(y2, x2));
end