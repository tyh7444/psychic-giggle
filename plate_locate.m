function [plate_img, plate_rect, blue_mask] = plate_locate(img, method, varargin)
% plate_locate - 车牌定位模块

if nargin < 2
    method = 'color';
end

if size(img, 3) ~= 3
    error('plate_locate: 输入图像必须是RGB彩色图像');
end

[h_orig, w_orig, ~] = size(img);
max_dim = 800;
scale_factor = 1;
img_orig = img;

if max(h_orig, w_orig) > max_dim
    scale_factor = max_dim / max(h_orig, w_orig);
    new_h = round(h_orig * scale_factor);
    new_w = round(w_orig * scale_factor);
    img = resize_rgb(img, [new_h, new_w]);
end

[plate_img, plate_rect, blue_mask] = locate_by_color_simple(img, varargin{:});

if scale_factor < 1
    plate_rect = round(plate_rect / scale_factor);
    plate_rect(1) = max(1, plate_rect(1));
    plate_rect(2) = max(1, plate_rect(2));
    plate_rect(3) = min(w_orig - plate_rect(1) + 1, plate_rect(3));
    plate_rect(4) = min(h_orig - plate_rect(2) + 1, plate_rect(4));
    plate_img = img_orig(plate_rect(2):plate_rect(2)+plate_rect(4)-1, ...
                         plate_rect(1):plate_rect(1)+plate_rect(3)-1, :);
end
end

function [plate_img, plate_rect, blue_mask] = locate_by_color_simple(img, T)
[height, width, ~] = size(img);

R = double(img(:,:,1));
G = double(img(:,:,2));
B = double(img(:,:,3));

blue_mask_A = (B > (R + G)) & (B > 50) & (B < 180);
total_RGB = R + G + B + 1;
blue_ratio = B ./ total_RGB;
blue_mask_B = (blue_ratio > 0.38) & (B > 90) & (B < 210);
blue_mask_C = (B > R * 1.3) & (B > G * 1.3) & (B > 60) & (B < 200);
blue_mask = blue_mask_A | (blue_mask_B & blue_mask_C);

blue_mask = blue_mask & (R < 150) & (G < 150);

se = ones(5, 5);
blue_mask_closed = my_imclose(blue_mask, se);

min_blue_area = round(height * width * 0.001);
min_blue_area = max(200, min(min_blue_area, 1000));
blue_mask_clean = my_bwareaopen(blue_mask_closed, min_blue_area);

row_blue_count = sum(blue_mask_clean, 2);

if nargin < 2 || isempty(T)
    T = max(row_blue_count) * 0.15;
end

valid_rows = find(row_blue_count > T);

thresholds = [0.10, 0.05, 0.03, 0.01];
t_idx = 1;
while isempty(valid_rows) && t_idx <= length(thresholds)
    T = max(row_blue_count) * thresholds(t_idx);
    T = max(T, 3);
    valid_rows = find(row_blue_count > T);
    t_idx = t_idx + 1;
end

if isempty(valid_rows)
    [plate_img, plate_rect, blue_mask] = locate_by_edge_simple(img);
    return;
end

[row_regions] = my_find_regions(valid_rows);
num_regions = length(row_regions);

max_blue = 0;
best_region = 1;
for i = 1:num_regions
    region_blue = sum(row_blue_count(row_regions{i}));
    if region_blue > max_blue
        max_blue = region_blue;
        best_region = i;
    end
end

py1 = row_regions{best_region}(1);
py2 = row_regions{best_region}(end);

expand_h = round((py2 - py1) * 0.1);
py1 = max(1, py1 - expand_h);
py2 = min(height, py2 + expand_h);

plate_row_region = blue_mask_clean(py1:py2, :);
col_blue_count = sum(plate_row_region, 1);

if nargin < 2 || isempty(T)
    T_col = max(col_blue_count) * 0.15;
else
    T_col = max(col_blue_count) * 0.12;
end

valid_cols = find(col_blue_count > T_col);

col_thresholds = [0.08, 0.05];
t_idx = 1;
while isempty(valid_cols) && t_idx <= length(col_thresholds)
    T_col = max(col_blue_count) * col_thresholds(t_idx);
    T_col = max(T_col, 2);
    valid_cols = find(col_blue_count > T_col);
    t_idx = t_idx + 1;
end

if isempty(valid_cols)
    plate_img = img(py1:py2, :, :);
    plate_rect = [1, py1, width, py2 - py1 + 1];
    return;
end

[col_regions] = my_find_regions(valid_cols);
num_col_regions = length(col_regions);

max_col_blue = 0;
best_col_region = 1;
for i = 1:num_col_regions
    region_blue = sum(col_blue_count(col_regions{i}));
    if region_blue > max_col_blue
        max_col_blue = region_blue;
        best_col_region = i;
    end
end

px1 = col_regions{best_col_region}(1);
px2 = col_regions{best_col_region}(end);

region_width = px2 - px1 + 1;
plate_width_expanded = round(region_width * 1.02);
expand_w = round((plate_width_expanded - region_width) / 2);
px1 = max(1, px1 - expand_w);
px2 = min(width, px2 + expand_w);

plate_img = img(py1:py2, px1:px2, :);
plate_rect = [px1, py1, px2 - px1 + 1, py2 - py1 + 1];

end

function [plate_img, plate_rect, blue_mask] = locate_by_edge_simple(img)
[height, width, ~] = size(img);

img_gray = my_rgb2gray(img);

Gx = [-1 0 1; -2 0 2; -1 0 1];
Gy = [-1 -2 -1; 0 0 0; 1 2 1];

grad_x = conv2(img_gray, Gx, 'same');
grad_y = conv2(img_gray, Gy, 'same');
mag = sqrt(grad_x.^2 + grad_y.^2);

thresh = 0.1 * max(mag(:));
edges = mag > thresh;

se = ones(10, 25);
edges_closed = my_imclose(edges, se);
edges_filled = my_imfill(edges_closed);
edges_clean = my_bwareaopen(edges_filled, 500);

[label_img, num_objects] = my_labeling(edges_clean);

if num_objects == 0
    plate_img = img;
    plate_rect = [1, 1, width, height];
    blue_mask = [];
    return;
end

stats = my_get_stats(label_img, num_objects);

plate_candidates = [];
for i = 1:length(stats)
    bb = stats(i).bb;
    aspect_ratio = bb(3) / bb(4);
    if aspect_ratio > 2.0 && aspect_ratio < 6.0 && bb(3) > 50 && bb(4) > 15
        plate_candidates = [plate_candidates; bb, stats(i).area];
    end
end

if isempty(plate_candidates)
    for i = 1:length(stats)
        bb = stats(i).bb;
        if bb(3) > 40 && bb(4) > 10
            plate_candidates = [plate_candidates; bb, stats(i).area];
        end
    end
end

if isempty(plate_candidates)
    plate_img = img;
    plate_rect = [1, 1, width, height];
    blue_mask = [];
    return;
end

[~, idx] = max(plate_candidates(:, 5));
bb = plate_candidates(idx, 1:4);

px1 = max(1, round(bb(1)));
py1 = max(1, round(bb(2)));
w = round(bb(3));
h = round(bb(4));
px2 = min(width, px1 + w - 1);
py2 = min(height, py1 + h - 1);

plate_img = img(py1:py2, px1:px2, :);
plate_rect = [px1, py1, px2 - px1 + 1, py2 - py1 + 1];
blue_mask = [];
end

function [plate_img, plate_rect, blue_mask] = locate_by_morph_simple(img)
[height, width, ~] = size(img);

img_gray = my_rgb2gray(img);

se_tophat = ones(31, 31);
se_tophat(1:10, :) = 0;
se_tophat(end-9:end, :) = 0;
se_tophat(:, 1:10) = 0;
se_tophat(:, end-9:end) = 0;

opened = my_imopen(img_gray, se_tophat);
img_tophat = img_gray - opened;

level = my_graythresh(img_tophat);
img_bw = img_tophat > (level * 255);

se_h = ones(1, 30);
se_v = ones(5, 1);

img_erode = my_imerode(img_bw, se_v);
img_dilate = my_imdilate(img_erode, se_h);

img_filled = my_imfill(img_dilate);
img_clean = my_bwareaopen(img_filled, 500);

[label_img, num_objects] = my_labeling(img_clean);

if num_objects == 0
    plate_img = img;
    plate_rect = [1, 1, width, height];
    blue_mask = [];
    return;
end

stats = my_get_stats(label_img, num_objects);

plate_candidates = [];
for i = 1:length(stats)
    bb = stats(i).bb;
    aspect = bb(3) / bb(4);
    if aspect > 2.0 && aspect < 6.0 && bb(3) > 60
        plate_candidates = [plate_candidates; bb, stats(i).area];
    end
end

if isempty(plate_candidates)
    [~, idx] = max([stats.area]);
    bb = stats(idx).bb;
else
    [~, idx] = max(plate_candidates(:, 5));
    bb = plate_candidates(idx, 1:4);
end

px1 = max(1, round(bb(1)));
py1 = max(1, round(bb(2)));
px2 = min(width, px1 + round(bb(3)) - 1);
py2 = min(height, py1 + round(bb(4)) - 1);

plate_img = img(py1:py2, px1:px2, :);
plate_rect = [px1, py1, px2 - px1 + 1, py2 - py1 + 1];
blue_mask = [];
end

function regions = my_find_regions(indices)
if isempty(indices)
    regions = {};
    return;
end

indices = indices(:);
diffs = diff(indices);
break_points = find(diffs > 1);

regions = {};
start_idx = 1;
for i = 1:length(break_points)
    regions{end+1} = indices(start_idx:break_points(i));
    start_idx = break_points(i) + 1;
end
regions{end+1} = indices(start_idx:end);
end

function img_gray = my_rgb2gray(img)
if size(img, 3) == 1
    img_gray = double(img);
else
    img_gray = 0.2989 * double(img(:,:,1)) + ...
               0.5870 * double(img(:,:,2)) + ...
               0.1140 * double(img(:,:,3));
end
end

function img_resized = resize_rgb(img, target_size)
if size(img, 3) == 3
    out = zeros([target_size(1), target_size(2), 3]);
    for c = 1:3
        out(:,:,c) = my_resize(double(img(:,:,c)), target_size);
    end
    img_resized = uint8(out);
else
    img_resized = uint8(my_resize(double(img), target_size));
end
end

function out = my_resize(img, target_size)
[h, w] = size(img);
new_h = target_size(1);
new_w = target_size(2);

[x_old, y_old] = meshgrid(linspace(1, w, new_w), linspace(1, h, new_h));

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

function out = my_imclose(bw, se)
out = my_imerode(my_imdilate(bw, se), se);
end

function out = my_imopen(bw, se)
out = my_imdilate(my_imerode(bw, se), se);
end

function out = my_imdilate(bw, se)
out = conv2(double(bw), double(se), 'same') > 0;
end

function out = my_imerode(bw, se)
nz = sum(se(:) > 0);
out = conv2(double(bw), double(se), 'same') >= nz;
end

function out = my_imfill(bw)
[h, w] = size(bw);
filled_bg = false(h, w);
stack = [];

for x = 1:w
    if ~bw(1, x), stack = [stack; 1, x]; end
    if ~bw(h, x), stack = [stack; h, x]; end
end
for y = 1:h
    if ~bw(y, 1), stack = [stack; y, 1]; end
    if ~bw(y, w), stack = [stack; y, w]; end
end

while ~isempty(stack)
    pos = stack(1, :);
    stack(1, :) = [];
    y = pos(1); x = pos(2);
    if y < 1 || y > h || x < 1 || x > w, continue; end
    if bw(y, x) || filled_bg(y, x), continue; end
    filled_bg(y, x) = true;
    stack = [stack; y-1, x; y+1, x; y, x-1; y, x+1];
end

out = ~filled_bg;
end

function [label_img, num_objects] = my_labeling(bw)
[h, w] = size(bw);
label_img = zeros(h, w);
current_label = 0;

for y = 1:h
    for x = 1:w
        if ~bw(y, x), continue; end
        
        neighbor_label = 0;
        if x > 1 && label_img(y, x-1) > 0
            neighbor_label = label_img(y, x-1);
        elseif y > 1 && label_img(y-1, x) > 0
            neighbor_label = label_img(y-1, x);
        elseif y > 1 && x > 1 && label_img(y-1, x-1) > 0
            neighbor_label = label_img(y-1, x-1);
        elseif y > 1 && x < w && label_img(y-1, x+1) > 0
            neighbor_label = label_img(y-1, x+1);
        end
        
        if neighbor_label == 0
            current_label = current_label + 1;
            label_img(y, x) = current_label;
        else
            label_img(y, x) = neighbor_label;
        end
    end
end

num_objects = current_label;
end

function stats = my_get_stats(label_img, num_objects)
[h, w] = size(label_img);
stats = [];

for i = 1:num_objects
    mask = label_img == i;
    pixels = find(mask);
    [rows, cols] = ind2sub([h, w], pixels);
    
    bb_x = min(cols);
    bb_y = min(rows);
    bb_w = max(cols) - bb_x + 1;
    bb_h = max(rows) - bb_y + 1;
    
    stats(i).area = length(pixels);
    stats(i).bb = [bb_x, bb_y, bb_w, bb_h];
end
end

function out = my_bwareaopen(bw, min_area)
[label_img, num_objects] = my_labeling(bw);
out = false(size(bw));

for i = 1:num_objects
    mask = label_img == i;
    if sum(mask(:)) >= min_area
        out(mask) = true;
    end
end
end

function level = my_graythresh(img)
img = double(img(:));

num_bins = 256;
counts = histcounts(img, 0:num_bins);
counts = counts / sum(counts);

omega = cumsum(counts);
mu = cumsum((0:num_bins-1) .* counts);
mu_t = mu(end);

sigma_b_squared = (mu_t * omega - mu).^2 ./ (omega .* (1 - omega));
sigma_b_squared(omega == 0 | omega == 1) = 0;

[~, idx] = max(sigma_b_squared);
level = (idx - 1) / (num_bins - 1);
if level == 0, level = 0.01; end
if level == 1, level = 0.99; end
end
