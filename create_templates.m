function create_templates(save_path)
% create_templates - 管道匹配模板库生成
%   通过模拟测试图像的处理管道来生成模板
%   确保模板字符与分割后的测试字符视觉效果一致
%
%   关键思路：模板字符必须经历与测试字符相同的处理流程
%   蓝底白字渲染 → 灰度化 → histeq → medfilt2 → 二值化 → 归一化

if nargin < 1
    save_path = fullfile(pwd, 'templates');
end

if ~exist(save_path, 'dir')
    mkdir(save_path);
end

% 模板输出尺寸
template_height = 42;
template_width  = 24;

% 省份简称（31个）
provinces = {
    '京','津','沪','渝',...
    '冀','豫','云','辽','黑','湘','皖','鲁','新','苏','浙','赣','鄂','桂','甘',...
    '晋','蒙','陕','吉','闽','贵','粤','青','藏','川','宁','琼' ...
    };

fprintf('=== 管道匹配模板库生成 ===\n');
fprintf('原理：模拟车牌渲染→预处理→分割→归一化全流程\n\n');

% ===== 1. 省份模板 =====
fprintf('生成省份简称模板（31个）...\n');
for i = 1:length(provinces)
    img = pipe_matched_template(provinces{i}, template_height, template_width);
    filename = fullfile(save_path, ['prov_' provinces{i} '.png']);
    imwrite(img, filename);
end
fprintf('  完成！\n');

% ===== 2. 数字模板 =====
fprintf('生成数字模板（10个）...\n');
for i = 0:9
    img = pipe_matched_template(num2str(i), template_height, template_width);
    filename = fullfile(save_path, ['digit_' num2str(i) '.png']);
    imwrite(img, filename);
end
fprintf('  完成！\n');

% ===== 3. 字母模板 =====
fprintf('生成字母模板（24个）...\n');
letters = setdiff('A':'Z', ['I', 'O']);
for i = 1:length(letters)
    img = pipe_matched_template(letters(i), template_height, template_width);
    filename = fullfile(save_path, ['letter_' letters(i) '.png']);
    imwrite(img, filename);
end
fprintf('  完成！\n');

total = length(provinces) + 10 + length(letters);
fprintf('\n模板库生成完毕！共 %d 个模板\n', total);

% ===== 4. 模板索引 =====
template_index = struct();
template_index.provinces = provinces;
template_index.digits = arrayfun(@num2str, 0:9, 'UniformOutput', false);
template_index.letters = arrayfun(@(c) c, letters, 'UniformOutput', false);
template_index.all_chars = [provinces, template_index.digits, template_index.letters];
template_index.height = template_height;
template_index.width = template_width;

save(fullfile(save_path, 'template_index.mat'), 'template_index');
fprintf('模板索引已保存。\n');
end

function img_out = pipe_matched_template(char_str, out_h, out_w)
% 通过模拟完整处理管道来生成模板
% 1. 在蓝色背景上渲染白色字符（模拟 gen_realistic_test）
% 2. 灰度化（模拟char_segment预处理）
% 3. 增强+去噪（模拟histeq+medfilt2）
% 4. 二值化（模拟Otsu binarization）
% 5. 缩放到目标尺寸

% --- 步骤1：渲染字符到蓝色背景 ---
render_h = 140;
render_w = 80;
font_size = round(render_h * 0.5);  % =154, 与 gen_realistic_test 一致

fig = figure('Visible', 'off', 'Position', [100 100 render_w*3 render_h*3]);

% 蓝色背景（模拟车牌底色）
bg = uint8(zeros(render_h, render_w, 3));
for y = 1:render_h
    for x = 1:render_w
        bg(y, x, 1) = uint8(25 + randi([-5, 8]));
        bg(y, x, 2) = uint8(48 + randi([-8, 12]));
        bg(y, x, 3) = uint8(178 + randi([-10, 15]));
    end
end

imshow(bg);
hold on;

% 渲染白色字符（与gen_realistic_test完全一致的参数）
text(render_w/2, render_h/2 + 2, char_str, ...
    'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', ...
    'FontSize', font_size, ...
    'FontWeight', 'bold', ...
    'FontName', 'SimHei', ...
    'Color', 'white');

hold off;
frame = getframe(gca);
plate_rgb = frame.cdata;
close(fig);

% 裁剪
if size(plate_rgb, 1) > render_h
    plate_rgb = plate_rgb(1:render_h, :, :);
end
if size(plate_rgb, 2) > render_w
    plate_rgb = plate_rgb(:, 1:render_w, :);
end

% --- 步骤2-4：模拟char_segment的预处理管道 ---
% 灰度化
plate_gray = compat('rgb2gray', plate_rgb);

% 对比度增强
plate_enhanced = compat('histeq', plate_gray);

% 中值滤波去噪
plate_denoised = compat('medfilt2', plate_enhanced, [3 3]);

% Otsu二值化
level = compat('graythresh', plate_denoised);
plate_bw = compat('im2bw', plate_denoised, level);

% 确保白色字符=1
if mean(plate_bw(:)) > 0.5
    plate_bw = ~plate_bw;
end

% 去小面积噪声
plate_bw = compat('bwareaopen', plate_bw, 8);

% --- 步骤5：找到字符区域并提取 ---
% 使用连通域分析找到字符
CC = compat('bwconncomp', plate_bw);

if CC.NumObjects == 0
    % 回退：直接使用整个图像
    char_region = plate_bw;
else
    % 找到最大的连通区域（应该是字符）
    max_area = 0;
    best_idx = 1;
    for i = 1:CC.NumObjects
        area = length(CC.PixelIdxList{i});
        if area > max_area
            max_area = area;
            best_idx = i;
        end
    end

    % 提取该区域
    [rows, cols] = ind2sub(size(plate_bw), CC.PixelIdxList{best_idx});
    r1 = min(rows); r2 = max(rows);
    c1 = min(cols); c2 = max(cols);
    char_region = plate_bw(r1:r2, c1:c2);
end

% --- 步骤6：缩放到模板尺寸（保持宽高比，与char_segment一致）---
[h, w] = size(char_region);
if h > 0 && w > 0
    % 保持宽高比：将字符按比例缩放后居中（letterboxing）
    char_d = double(char_region);
    scale = min(out_h / h, out_w / w);
    new_h = round(h * scale);
    new_w = round(w * scale);

    if new_h >= 2 && new_w >= 2
        scaled = compat('imresize', logical(char_region), [new_h, new_w]);
        if ~islogical(scaled), scaled = scaled > 0.5; end
    else
        scaled = logical(char_region);
        new_h = h; new_w = w;
    end

    % 居中放入目标画布
    img_out = false(out_h, out_w);
    y_off = max(1, floor((out_h - new_h) / 2) + 1);
    x_off = max(1, floor((out_w - new_w) / 2) + 1);
    y_end = min(out_h, y_off + new_h - 1);
    x_end = min(out_w, x_off + new_w - 1);
    img_out(y_off:y_end, x_off:x_end) = scaled(1:(y_end-y_off+1), 1:(x_end-x_off+1));
else
    img_out = false(out_h, out_w);
end

% 确保逻辑类型
img_out = logical(img_out);
end
