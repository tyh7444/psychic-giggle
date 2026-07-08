function [chars, char_imgs, char_rects] = char_segment_simple(plate_img)
% char_segment_simple - 简单的车牌字符分割模块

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
col_sum = col_sum / max(col_sum);

threshold = 0.1;
char_cols = col_sum > threshold;

regions = [];
in_region = false;
start_col = 1;

for c = 1:plate_w
    if char_cols(c) && ~in_region
        in_region = true;
        start_col = c;
    elseif ~char_cols(c) && in_region
        in_region = false;
        if c - start_col >= 5
            regions = [regions; start_col, c-1];
        end
    end
end

if in_region && plate_w - start_col >= 5
    regions = [regions; start_col, plate_w];
end

chars = {};
char_rects = [];

for i = 1:size(regions, 1)
    start_col = regions(i, 1);
    end_col = regions(i, 2);
    
    region_bw = bw(:, start_col:end_col);
    row_sum = sum(region_bw, 2);
    row_mask = row_sum > 0;
    
    rows = find(row_mask);
    if isempty(rows)
        continue;
    end
    
    start_row = max(1, rows(1) - 2);
    end_row = min(plate_h, rows(end) + 2);
    
    char_img = bw(start_row:end_row, start_col:end_col);
    char_h = end_row - start_row + 1;
    char_w = end_col - start_col + 1;
    
    if char_h < plate_h * 0.3 || char_w < plate_w * 0.03
        continue;
    end
    
    chars{end+1} = char_img;
    char_rects(end+1, :) = [start_col, start_row, char_w, char_h];
end

n_chars = length(chars);

if n_chars < 7 && n_chars > 0
    first_char_x = char_rects(1, 1);
    
    if first_char_x > plate_w * 0.15
        province_region = plate_gray(:, 1:round(plate_w/5));
        province_bw = double(province_region) > 140;
        
        col_sum_p = sum(province_bw, 1);
        col_sum_p = col_sum_p / max(col_sum_p);
        char_cols_p = col_sum_p > 0.1;
        
        regions_p = [];
        in_region_p = false;
        start_col_p = 1;
        
        for c = 1:size(province_region, 2)
            if char_cols_p(c) && ~in_region_p
                in_region_p = true;
                start_col_p = c;
            elseif ~char_cols_p(c) && in_region_p
                in_region_p = false;
                if c - start_col_p >= 5
                    regions_p = [regions_p; start_col_p, c-1];
                end
            end
        end
        
        if ~isempty(regions_p)
            all_start = min(regions_p(:, 1));
            all_end = max(regions_p(:, 2));
            
            region_bw_p = province_bw(:, all_start:all_end);
            row_sum_p = sum(region_bw_p, 2);
            row_mask_p = row_sum_p > 0;
            rows_p = find(row_mask_p);
            
            if ~isempty(rows_p)
                start_row_p = max(1, rows_p(1) - 2);
                end_row_p = min(size(province_region, 1), rows_p(end) + 2);
                
                char_region = province_bw(start_row_p:end_row_p, all_start:all_end);
                
                if sum(char_region(:)) >= 8
                    chars{end+1} = char_region;
                    char_rects(end+1, :) = [all_start, start_row_p, all_end-all_start+1, end_row_p-start_row_p+1];
                end
            end
        end
    end
end

if ~isempty(char_rects)
    [~, sort_idx] = sort(char_rects(:, 1));
    chars = chars(sort_idx);
    char_rects = char_rects(sort_idx, :);
end

n_chars = length(chars);

for i = 1:n_chars
    if ~isempty(chars{i}) && any(chars{i}(:))
        char_bw = logical(chars{i});
        ratio = mean(double(char_bw(:)));
        
        if ratio > 0.7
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
        scale_h = norm_h / h_char;
        scale_w = norm_w / w_char;
        
        new_h = norm_h;
        new_w = round(w_char * scale_h);
        
        if new_w < 1, new_w = 1; end
        
        char_norm = imresize(logical(char_img), [new_h, new_w]);
        
        if new_w < norm_w
            pad_w = norm_w - new_w;
            char_norm = [char_norm, false(new_h, pad_w)];
        elseif new_w > norm_w
            char_norm = char_norm(:, 1:norm_w);
        end
        
        char_imgs{i} = logical(char_norm);
    end
end
end
