function [chars, char_imgs, char_rects] = char_segment(plate_img)
% char_segment - 改进版车牌字符分割 (v4.0)
%   多策略二值化 + 连通域分析 + 分隔符去除 + 智能拆分 + 灰度投影恢复
%
%   改进要点：
%     1. Otsu自适应二值化替代固定阈值
%     2. 连通域分析(CC)替代纯投影分割
%     3. 色彩辅助增强（蓝牌专用）
%     4. 去除分隔符圆点
%     5. 投影波谷智能拆分粘连字符
%     6. 灰度投影恢复遗漏字符
%
%   用法：
%     [chars, char_imgs, char_rects] = char_segment(plate_img)
%
%   输出：
%     chars     - 原始尺寸的字符二值图像cell数组
%     char_imgs - 归一化(42×24)的字符二值图像cell数组
%     char_rects- N×4 矩阵 [x, y, w, h]

% ============================================================
% Step 1: 预处理
% ============================================================
if size(plate_img, 3) == 3
    r = double(plate_img(:,:,1));
    g = double(plate_img(:,:,2));
    b = double(plate_img(:,:,3));
    plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);

    % 色彩辅助增强：蓝底白字 → B通道减去max(R,G)增强白色字符
    color_enh = b - max(r, g);
    color_enh = (color_enh - min(color_enh(:))) / ...
                (max(color_enh(:)) - min(color_enh(:)) + 1) * 255;
    color_enh = uint8(color_enh);
else
    plate_gray = plate_img;
    color_enh = plate_gray;
end

[plate_h, plate_w] = size(plate_gray);

% 去噪 + 增强
plate_enhanced = compat('histeq', plate_gray);
plate_denoised = compat('medfilt2', plate_enhanced, [3 3]);
color_denoised = compat('medfilt2', color_enh, [3 3]);

% ============================================================
% Step 2: 多策略二值化
% ============================================================

% 策略1：Otsu二值化（主要策略）
level1 = compat('graythresh', plate_denoised);
bw1 = compat('im2bw', plate_denoised, level1);
if mean(bw1(:)) > 0.5, bw1 = ~bw1; end

% 策略2：色彩辅助Otsu
level2 = compat('graythresh', color_denoised);
bw2 = compat('im2bw', color_denoised, level2);
if mean(bw2(:)) > 0.5, bw2 = ~bw2; end

% 策略3：基于均值和标准差的动态阈值（处理光照不均）
gm = double(mean(plate_denoised(:)));
gs = double(std(double(plate_denoised(:))));
hi_th = max(85, min(175, gm + 0.6 * gs));
bw3 = double(plate_denoised) > hi_th;
if mean(bw3(:)) < 0.03
    bw3 = double(plate_denoised) > (gm + 0.3 * gs);
end
if mean(bw3(:)) > 0.5, bw3 = ~bw3; end

% ============================================================
% Step 3: 对每种二值化做连通域分析，选最佳结果
% ============================================================
strategies = {bw1, bw2, bw3};
best_chars = {};
best_rects = [];
best_bw = bw1;
best_score = -Inf;

for si = 1:length(strategies)
    bw = strategies{si};
    [cc_chars, cc_rects] = extract_chars_cc(bw, plate_h, plate_w);
    n = length(cc_chars);

    % 评分：优先选接近7个字符的策略
    score = n * 1.0;
    if n >= 3 && ~isempty(cc_rects)
        widths = cc_rects(:, 3);
        w_median = median(widths);
        if w_median > 0
            w_consistency = 1.0 - std(widths) / max(w_median, 1);
            score = score + w_consistency * 2.0;
        end
    end
    if n == 7, score = score + 3.0; end

    if score > best_score
        best_score = score;
        best_chars = cc_chars;
        best_rects = cc_rects;
        best_bw = bw;
    end
end

% 按x坐标排序
if ~isempty(best_rects)
    [~, sx] = sort(best_rects(:, 1));
    best_chars = best_chars(sx);
    best_rects = best_rects(sx, :);
end

if isempty(best_chars)
    char_imgs = {};
    chars = {};
    char_rects = [];
    return;
end

% ============================================================
% Step 4: 合并碎片（如汉字被拆成多个组件）
% ============================================================
expected_char_w = plate_w / 8.5;
max_single_w = expected_char_w * 1.35;

[best_chars, best_rects] = merge_narrow_fragments(...
    best_chars, best_rects, best_bw, expected_char_w, max_single_w);

if ~isempty(best_rects)
    [~, sx] = sort(best_rects(:, 1));
    best_chars = best_chars(sx);
    best_rects = best_rects(sx, :);
end

% ============================================================
% Step 5: 如果字符不足7个，尝试补充遗漏字符
% ============================================================
if length(best_chars) < 7
    % 使用更宽松的Otsu二值化查找遗漏字符
    level_raw = compat('graythresh', plate_gray);
    bw_raw = compat('im2bw', plate_gray, level_raw);
    if mean(bw_raw(:)) > 0.5, bw_raw = ~bw_raw; end
    % 内联面积过滤避免compat('bwareaopen')的兼容问题
    CC_raw = my_bwconncomp(bw_raw);
    bw_raw = false(size(bw_raw));
    for ci = 1:CC_raw.NumObjects
        if length(CC_raw.PixelIdxList{ci}) >= 20
            bw_raw(CC_raw.PixelIdxList{ci}) = true;
        end
    end

    [extra_chars, extra_rects] = extract_chars_cc(bw_raw, plate_h, plate_w);

    % 只添加不重叠的新字符
    for i = 1:length(extra_chars)
        er = extra_rects(i, :);
        cx = er(1) + er(3)/2;

        is_new = true;
        for j = 1:size(best_rects, 1)
            br = best_rects(j, :);
            if cx >= br(1) - 3 && cx <= br(1) + br(3) + 3
                is_new = false;
                break;
            end
        end

        if is_new && er(1) > 2 && er(1)+er(3) < plate_w-2
            best_chars{end+1} = extra_chars{i};
            best_rects(end+1, :) = er;
        end
    end

    if ~isempty(best_rects)
        [~, sx] = sort(best_rects(:, 1));
        best_chars = best_chars(sx);
        best_rects = best_rects(sx, :);
    end
end

% ============================================================
% Step 6: 去除分隔符圆点（位于位置2和3之间的小点）
% ============================================================
if length(best_chars) >= 5
    areas = best_rects(:, 3) .* best_rects(:, 4);
    widths = best_rects(:, 3);
    heights = best_rects(:, 4);
    median_area = median(areas);
    median_w = median(widths);
    median_h = median(heights);

    keep = true(length(best_chars), 1);
    for i = 1:length(best_chars)
        w_i = widths(i);
        h_i = heights(i);
        area_i = areas(i);

        % 分隔符特征：面积小、宽度窄、高度矮、位置在中间偏上
        is_dot = (area_i < median_area * 0.18 && ...
                  w_i < median_w * 0.35 && ...
                  h_i < median_h * 0.60);

        if is_dot
            cy = best_rects(i, 2) + h_i / 2;
            if abs(cy - plate_h/2) < plate_h * 0.3
                keep(i) = false;
            end
        end
    end

    best_chars = best_chars(keep);
    best_rects = best_rects(keep, :);
end

% ============================================================
% Step 7: 尝试水平腐蚀分离粘连字符
% ============================================================
if length(best_chars) < 7
    se_h = compat('strel', 'rectangle', [1, 3]);
    bw_eroded = compat('imerode', best_bw, se_h);

    [eroded_chars, eroded_rects] = extract_chars_cc_simple(...
        bw_eroded, plate_h, plate_w);

    if length(eroded_chars) > length(best_chars) && length(eroded_chars) <= 10
        best_chars = eroded_chars;
        best_rects = eroded_rects;

        if ~isempty(best_rects)
            [~, sx] = sort(best_rects(:, 1));
            best_chars = best_chars(sx);
            best_rects = best_rects(sx, :);
        end

        % 重新合并碎片并去除分隔符
        [best_chars, best_rects] = merge_narrow_fragments(...
            best_chars, best_rects, best_bw, expected_char_w, max_single_w);

        if ~isempty(best_rects)
            [~, sx] = sort(best_rects(:, 1));
            best_chars = best_chars(sx);
            best_rects = best_rects(sx, :);
        end

        % 再次去除分隔符
        if length(best_chars) >= 5
            areas2 = best_rects(:, 3) .* best_rects(:, 4);
            w2 = best_rects(:, 3);
            h2 = best_rects(:, 4);
            ma2 = median(areas2); mw2 = median(w2); mh2 = median(h2);
            keep2 = true(length(best_chars), 1);
            for k = 1:length(best_chars)
                if areas2(k) < ma2 * 0.18 && w2(k) < mw2 * 0.35 && h2(k) < mh2 * 0.60
                    cy = best_rects(k, 2) + h2(k)/2;
                    if abs(cy - plate_h/2) < plate_h * 0.3
                        keep2(k) = false;
                    end
                end
            end
            best_chars = best_chars(keep2);
            best_rects = best_rects(keep2, :);
        end
    end
end

% ============================================================
% Step 8: 拆分宽区域（粘连字符）
% ============================================================
% 计算平滑投影
vert_proj = sum(double(best_bw), 1);
if max(vert_proj) > 0
    vert_proj = vert_proj / max(vert_proj);
end

% 高斯平滑投影
sigma = max(1.5, plate_w * 0.01);
ksize = ceil(3 * sigma);
gauss_k = exp(-(-ksize:ksize).^2 / (2 * sigma^2));
gauss_k = gauss_k / sum(gauss_k);
proj_smooth = conv(vert_proj, gauss_k, 'same');

new_chars = {};
new_rects = [];

for i = 1:length(best_chars)
    r = best_rects(i, :);
    cw = r(3);

    % 只处理明显宽于平均值的区域
    % 使用OR条件：只要超过任一阈值就尝试拆分
    if cw > expected_char_w * 1.2 || cw > max_single_w
        x1 = max(1, floor(r(1)));
        x2 = min(plate_w, ceil(r(1) + cw));
        y1 = max(1, floor(r(2)));
        y2 = min(plate_h, ceil(r(2) + r(4)));

        % 在局部投影中找波谷
        local_proj = proj_smooth(x1:x2);
        local_max = max(local_proj);

        if local_max > 0
            valley_threshold = local_max * 0.25;
            valleys = [];
            for j = 3:length(local_proj)-2
                if local_proj(j) < valley_threshold && ...
                   local_proj(j) < local_proj(j-1) && ...
                   local_proj(j) < local_proj(j+1) && ...
                   local_proj(j) < local_proj(j-2) && ...
                   local_proj(j) < local_proj(j+2)
                    valleys = [valleys, j]; %#ok<AGROW>
                end
            end

            % 筛选有效波谷：距边缘足够远
            min_char_w = expected_char_w * 0.35;
            good_valleys = [];
            for v = valleys
                if v > min_char_w && v < cw - min_char_w
                    good_valleys = [good_valleys, v]; %#ok<AGROW>
                end
            end

            if ~isempty(good_valleys)
                % 选择最接近中间且投影值最低的波谷
                mid = cw / 2;
                [~, best_idx] = min(arrayfun(@(v) ...
                    abs(v - mid) + local_proj(v) * 10, good_valleys));
                split_pt = x1 + good_valleys(best_idx) - 1;

                min_w = max(3, plate_w * 0.012);
                if split_pt - x1 > min_w && x2 - split_pt > min_w
                    char1 = best_bw(y1:y2, x1:split_pt);
                    char2 = best_bw(y1:y2, split_pt+1:x2);

                    if sum(char1(:)) >= 5 && sum(char2(:)) >= 5
                        new_chars{end+1} = char1;
                        new_rects(end+1, :) = [x1, y1, split_pt-x1+1, y2-y1+1];
                        new_chars{end+1} = char2;
                        new_rects(end+1, :) = [split_pt+1, y1, x2-split_pt, y2-y1+1];
                        continue;
                    end
                end
            end
        end

        % 投影拆分失败，尝试均分
        n_sub = max(2, round(cw / expected_char_w));
        part_w = floor(cw / n_sub);
        for p = 1:n_sub
            sx1 = x1 + (p-1) * part_w;
            sx2 = x1 + p * part_w - 1;
            if p == n_sub, sx2 = x2; end
            sw = sx2 - sx1 + 1;
            if sw >= max(3, plate_w * 0.01)
                char_img = best_bw(y1:y2, sx1:sx2);
                if sum(char_img(:)) >= 5
                    new_chars{end+1} = char_img;
                    new_rects(end+1, :) = [sx1, y1, sw, y2-y1+1];
                end
            end
        end
        continue;
    end

    % 正常宽度，保留
    new_chars{end+1} = best_chars{i};
    new_rects(end+1, :) = r;
end

best_chars = new_chars;
best_rects = new_rects;

% 重新排序
if ~isempty(best_rects)
    [~, sx] = sort(best_rects(:, 1));
    best_chars = best_chars(sx);
    best_rects = best_rects(sx, :);
end

% ============================================================
% Step 9: 处理重叠区域
% ============================================================
if length(best_chars) >= 2
    n = length(best_chars);
    skip = false(n, 1);

    for i = 1:n
        if skip(i), continue; end
        r1 = best_rects(i, :);
        x1_s = r1(1); x1_e = r1(1) + r1(3);
        area1 = r1(3) * r1(4);

        for j = i+1:n
            if skip(j), continue; end
            r2 = best_rects(j, :);
            x2_s = r2(1); x2_e = r2(1) + r2(3);
            area2 = r2(3) * r2(4);

            overlap_x = min(x1_e, x2_e) - max(x1_s, x2_s);
            if overlap_x <= 0, continue; end

            min_w = min(r1(3), r2(3));
            overlap_ratio = overlap_x / max(min_w, 1);

            if overlap_ratio > 0.4
                area_ratio = min(area1, area2) / max(area1, area2);
                h_ratio = min(r1(4), r2(4)) / max(r1(4), r2(4));

                if area_ratio < 0.25 || h_ratio < 0.80
                    % 移除较小的
                    if area1 < area2 || r1(4) < r2(4)
                        skip(i) = true;
                    else
                        skip(j) = true;
                    end
                else
                    % 合并
                    nx1 = min(r1(1), r2(1));
                    ny1 = min(r1(2), r2(2));
                    nx2 = max(r1(1)+r1(3), r2(1)+r2(3));
                    ny2 = max(r1(2)+r1(4), r2(2)+r2(4));
                    best_rects(i, :) = [nx1, ny1, nx2-nx1, ny2-ny1];
                    best_chars{i} = best_bw(max(1,floor(ny1)):min(plate_h,ceil(ny2)), ...
                                            max(1,floor(nx1)):min(plate_w,ceil(nx2)));
                    skip(j) = true;
                end

                if skip(i), break; end
            end
        end
    end

    best_chars = best_chars(~skip);
    best_rects = best_rects(~skip, :);
end

% ============================================================
% Step 10: 灰度投影恢复遗漏字符
% ============================================================
if length(best_chars) < 7
    gray_proj = sum(double(plate_gray), 1);
    gray_smooth = conv(gray_proj, ones(1, 3)/3, 'same');

    % 找灰度投影的波峰
    w_peak = max(2, floor(plate_w * 0.012));
    peaks = [];
    for k = w_peak+1:length(gray_smooth)-w_peak
        left_max = max(gray_smooth(k-w_peak:k-1));
        right_max = max(gray_smooth(k+1:k+w_peak));
        if gray_smooth(k) > left_max && gray_smooth(k) > right_max
            peaks = [peaks; k, gray_smooth(k)]; %#ok<AGROW>
        end
    end

    % 按峰值排序
    if ~isempty(peaks)
        [~, pi] = sort(peaks(:, 2), 'descend');
        peaks = peaks(pi, :);
        edge_margin = floor(plate_w * 0.03);
        max_peak_h = peaks(1, 2);

        recovered = 0;
        for p = 1:min(size(peaks, 1), 12)
            if length(best_chars) + recovered >= 7, break; end

            p_center = peaks(p, 1);
            p_height = peaks(p, 2);

            if p_center < edge_margin || p_center > plate_w - edge_margin
                continue;
            end
            if p_height < max_peak_h * 0.20, continue; end

            % 检查是否已被覆盖
            is_new = true;
            for j = 1:size(best_rects, 1)
                r = best_rects(j, :);
                if p_center >= r(1) - 5 && p_center <= r(1) + r(3) + 5
                    is_new = false;
                    break;
                end
            end

            if ~is_new, continue; end

            % 提取字符区域
            half_w = floor(expected_char_w * 0.55);
            px1 = max(1, p_center - half_w);
            px2 = min(plate_w, p_center + half_w);

            if ~isempty(best_rects)
                median_y1 = median(best_rects(:, 2));
                median_y2 = median(best_rects(:, 2) + best_rects(:, 4));
                median_h = median_y2 - median_y1;
            else
                median_y1 = 0; median_y2 = plate_h; median_h = plate_h;
            end

            search_y1 = max(1, floor(median_y1 - median_h * 0.2));
            search_y2 = min(plate_h, ceil(median_y2 + median_h * 0.2));

            col_slice = best_bw(search_y1:search_y2, px1:px2);
            row_proj = sum(col_slice, 2);
            row_th = max(max(row_proj) * 0.12, 1);
            valid_rows = find(row_proj > row_th);

            if length(valid_rows) >= 3
                py1 = search_y1 + valid_rows(1) - 2;
                py2 = search_y1 + valid_rows(end) + 1;
                py1 = max(search_y1, min(py1, median_y1 + median_h * 0.15));
                py2 = min(search_y2, max(py2, median_y2 - median_h * 0.15));

                new_char = best_bw(py1:py2, px1:px2);
                n_white = sum(new_char(:));
                new_h = py2 - py1 + 1;

                if n_white >= 5 && (px2-px1+1) >= plate_w*0.012 && new_h >= median_h*0.45
                    best_chars{end+1} = new_char;
                    best_rects(end+1, :) = [px1, py1, px2-px1+1, new_h];
                    recovered = recovered + 1;
                end
            end
        end

        if recovered > 0
            [~, sx] = sort(best_rects(:, 1));
            best_chars = best_chars(sx);
            best_rects = best_rects(sx, :);
        end
    end
end

% ============================================================
% Step 11: 去除重复/高度重叠区域
% ============================================================
if length(best_chars) >= 2
    n = length(best_chars);
    keep = true(n, 1);
    for i = 1:n
        if ~keep(i), continue; end
        r1 = best_rects(i, :);
        for j = i+1:n
            if ~keep(j), continue; end
            r2 = best_rects(j, :);
            overlap = min(r1(1)+r1(3), r2(1)+r2(3)) - max(r1(1), r2(1));
            if overlap > 0
                overlap_ratio = overlap / min(r1(3), r2(3));
                if overlap_ratio > 0.5
                    % 保留较宽的
                    if r1(3) >= r2(3)
                        keep(j) = false;
                    else
                        keep(i) = false;
                        break;
                    end
                end
            end
        end
    end
    best_chars = best_chars(keep);
    best_rects = best_rects(keep, :);
end

% ============================================================
% Step 12: 确保白字黑底
% ============================================================
n_chars = length(best_chars);
for i = 1:n_chars
    if ~isempty(best_chars{i}) && any(best_chars{i}(:))
        char_bw = logical(best_chars{i});
        ratio = mean(double(char_bw(:)));

        if ratio > 0.6
            char_bw = ~char_bw;
        end

        best_chars{i} = char_bw;
    end
end

% ============================================================
% Step 13: 归一化
% ============================================================
norm_h = 42;
norm_w = 24;
char_imgs = cell(1, n_chars);

for i = 1:n_chars
    char_img = best_chars{i};
    [h_char, w_char] = size(char_img);

    if h_char > 0 && w_char > 0
        % 保持宽高比缩放
        scale = min(norm_h / h_char, norm_w / w_char) * 0.9;
        new_h = max(3, round(h_char * scale));
        new_w = max(2, round(w_char * scale));

        scaled = resize_2d(double(char_img), [new_h, new_w]);
        scaled = scaled > 0.5;

        % 居中放置
        char_norm = false(norm_h, norm_w);
        y_off = max(1, floor((norm_h - new_h) / 2) + 1);
        x_off = max(1, floor((norm_w - new_w) / 2) + 1);
        y_end = min(norm_h, y_off + new_h - 1);
        x_end = min(norm_w, x_off + new_w - 1);
        char_norm(y_off:y_end, x_off:x_end) = scaled(1:(y_end-y_off+1), 1:(x_end-x_off+1));

        char_imgs{i} = char_norm;
    else
        char_imgs{i} = false(norm_h, norm_w);
    end
end

% 输出原始尺寸字符
chars = best_chars;
char_rects = best_rects;
end

% ============================================================
% 辅助函数
% ============================================================

function [chars, rects] = extract_chars_cc(bw, plate_h, plate_w)
% 从二值图像中通过连通域分析提取字符
% 内联实现面积过滤，避免依赖compat bwareaopen

% 连通域标记
CC = my_bwconncomp(bw);

min_area = max(25, floor(plate_h * plate_w * 0.0005));
min_h = plate_h * 0.18;
max_h = plate_h * 0.88;
min_w = plate_w * 0.015;
max_w = plate_w * 0.32;

chars = {};
rects = [];

for i = 1:CC.NumObjects
    pixels = CC.PixelIdxList{i};
    area = length(pixels);
    if area < min_area, continue; end

    [rows, cols] = ind2sub([plate_h, plate_w], pixels);
    x1 = min(cols); x2 = max(cols);
    y1 = min(rows); y2 = max(rows);
    w = x2 - x1 + 1;
    h = y2 - y1 + 1;

    if h < min_h || h > max_h, continue; end
    if w < min_w || w > max_w, continue; end

    % 宽高比过滤
    aspect = w / max(h, 1);
    if aspect > 2.5 || aspect < 0.06, continue; end

    x1 = max(1, x1);
    y1 = max(1, y1);
    x2 = min(plate_w, x2);
    y2 = min(plate_h, y2);

    char_img = bw(y1:y2, x1:x2);
    chars{end+1} = char_img;
    rects(end+1, :) = [x1, y1, x2-x1+1, y2-y1+1]; %#ok<AGROW>
end
end

function [chars, rects] = extract_chars_cc_simple(bw, plate_h, plate_w)
% 简化版CC提取（不做形态学开运算）
CC = my_bwconncomp(bw);

min_area = max(25, floor(plate_h * plate_w * 0.0005));
min_h = plate_h * 0.18;
max_h = plate_h * 0.88;
min_w = plate_w * 0.015;
max_w = plate_w * 0.32;

chars = {};
rects = [];

for i = 1:CC.NumObjects
    pixels = CC.PixelIdxList{i};
    [rows, cols] = ind2sub([plate_h, plate_w], pixels);

    area = length(pixels);
    if area < min_area, continue; end

    x1 = min(cols); x2 = max(cols);
    y1 = min(rows); y2 = max(rows);
    w = x2 - x1 + 1;
    h = y2 - y1 + 1;

    if h < min_h || h > max_h, continue; end
    if w < min_w || w > max_w, continue; end

    aspect = w / max(h, 1);
    if aspect > 2.5 || aspect < 0.06, continue; end

    char_img = bw(y1:y2, x1:x2);
    chars{end+1} = char_img;
    rects(end+1, :) = [x1, y1, w, h]; %#ok<AGROW>
end
end

function [merged_chars, merged_rects] = merge_narrow_fragments(chars, rects, bw, expected_char_w, max_single_w)
% 合并窄小的相邻碎片（如汉字偏旁部首被分开）
if length(chars) < 2
    merged_chars = chars;
    merged_rects = rects;
    return;
end

merged_chars = {};
merged_rects = [];
i = 1;

while i <= length(chars)
    r = rects(i, :);

    if r(3) < expected_char_w * 0.4 && i < length(chars)
        merge_group = [i];
        merge_x1 = r(1);
        merge_y1 = r(2);
        merge_x2 = r(1) + r(3);
        merge_y2 = r(2) + r(4);

        j = i + 1;
        while j <= length(chars)
            r_j = rects(j, :);
            gap_j = r_j(1) - merge_x2;

            if gap_j < expected_char_w * 0.3 && r_j(3) < expected_char_w * 0.45
                merge_group = [merge_group, j]; %#ok<AGROW>
                merge_x2 = r_j(1) + r_j(3);
                merge_y1 = min(merge_y1, r_j(2));
                merge_y2 = max(merge_y2, r_j(2) + r_j(4));
                j = j + 1;
            else
                break;
            end
        end

        if length(merge_group) > 1
            merged_w = merge_x2 - merge_x1;
            merged_h = merge_y2 - merge_y1;

            if merged_w <= max_single_w
                merged_char = bw(max(1,floor(merge_y1)):min(size(bw,1),ceil(merge_y2)), ...
                                 max(1,floor(merge_x1)):min(size(bw,2),ceil(merge_x2)));
                merged_chars{end+1} = merged_char;
                merged_rects(end+1, :) = [merge_x1, merge_y1, merged_w, merged_h]; %#ok<AGROW>
                i = j;
                continue;
            end
        end
    end

    merged_chars{end+1} = chars{i};
    merged_rects(end+1, :) = r;
    i = i + 1;
end
end

function out = resize_2d(img, target_size)
% 双线性插值缩放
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

function CC = my_bwconncomp(bw)
% 内联连通域分析，返回兼容bwconncomp的结构体
[h, w] = size(bw);
labels = zeros(h, w);
current_label = 0;

% 第一遍扫描：8连通
for y = 1:h
    for x = 1:w
        if ~bw(y, x), continue; end

        neighbor_label = 0;
        if x > 1 && labels(y, x-1) > 0
            neighbor_label = labels(y, x-1);
        end
        if y > 1 && labels(y-1, x) > 0
            if neighbor_label == 0
                neighbor_label = labels(y-1, x);
            elseif neighbor_label ~= labels(y-1, x)
                % 等价合并：将较大标签替换为较小标签
                big = max(neighbor_label, labels(y-1, x));
                small = min(neighbor_label, labels(y-1, x));
                labels(labels == big) = small;
                neighbor_label = small;
            end
        end
        if y > 1 && x > 1 && labels(y-1, x-1) > 0
            if neighbor_label == 0
                neighbor_label = labels(y-1, x-1);
            elseif neighbor_label ~= labels(y-1, x-1)
                big = max(neighbor_label, labels(y-1, x-1));
                small = min(neighbor_label, labels(y-1, x-1));
                labels(labels == big) = small;
                neighbor_label = small;
            end
        end
        if y > 1 && x < w && labels(y-1, x+1) > 0
            if neighbor_label == 0
                neighbor_label = labels(y-1, x+1);
            elseif neighbor_label ~= labels(y-1, x+1)
                big = max(neighbor_label, labels(y-1, x+1));
                small = min(neighbor_label, labels(y-1, x+1));
                labels(labels == big) = small;
                neighbor_label = small;
            end
        end

        if neighbor_label == 0
            current_label = current_label + 1;
            labels(y, x) = current_label;
        else
            labels(y, x) = neighbor_label;
        end
    end
end

% 收集像素列表
unique_labels = unique(labels(labels > 0));
num_objects = length(unique_labels);
PixelIdxList = cell(1, num_objects);
for i = 1:num_objects
    PixelIdxList{i} = find(labels == unique_labels(i));
end

CC = struct('Connectivity', 8, 'ImageSize', [h, w], ...
    'NumObjects', num_objects, 'PixelIdxList', {PixelIdxList});
end
