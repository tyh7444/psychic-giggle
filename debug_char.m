function debug_char(img_path)
% debug_char - 字符识别诊断工具
%   可视化显示每一步处理的中间结果
%   帮助诊断识别不准确的根本原因
%
%   用法: debug_char('test_plate.jpg')
%         debug_char  % 使用默认测试图像

if nargin < 1 || isempty(img_path)
    % 查找可能的测试图像
    candidates = {'test_plate.jpg', 'test_car_scene.jpg', 'test_new.jpg', 'test_real.jpg'};
    img_path = '';
    for i = 1:length(candidates)
        if exist(candidates{i}, 'file')
            img_path = candidates{i};
            break;
        end
    end
    if isempty(img_path)
        error('未找到测试图像，请指定路径');
    end
end

fprintf('========================================\n');
fprintf('  字符识别诊断工具\n');
fprintf('  图像: %s\n', img_path);
fprintf('========================================\n\n');

% 1. 读取原图
img = imread(img_path);
fprintf('[1] 原图: %dx%dx%d\n', size(img, 1), size(img, 2), size(img, 3));

% 2. 定位
fprintf('[2] 车牌定位...\n');
[plate_img, plate_rect] = plate_locate(img, 'color', 0.15);
fprintf('    位置: [%d %d %d %d]\n', plate_rect(1), plate_rect(2), plate_rect(3), plate_rect(4));
fprintf('    车牌尺寸: %dx%d\n', size(plate_img, 1), size(plate_img, 2));

% 3. 分割
fprintf('[3] 字符分割...\n');
[chars, char_imgs, char_rects] = char_segment(plate_img);
n_chars = length(chars);
fprintf('    找到 %d 个字符\n', n_chars);

if n_chars == 0
    fprintf('    *** 未找到字符！这是识别失败的根本原因 ***\n');
    fprintf('    可能原因:\n');
    fprintf('      - 二值化阈值不合适\n');
    fprintf('      - 字符区域对比度太低\n');
    fprintf('      - 车牌定位不准确\n');
    return;
end

% 4. 识别
fprintf('[4] 字符识别...\n');
template_path = fullfile(pwd, 'templates');
if ~exist(fullfile(template_path, 'template_index.mat'), 'file')
    if exist(fullfile(pwd, '字符模板(4020)'), 'dir')
        create_templates_from_real(fullfile(pwd, '字符模板(4020)'), template_path);
    else
        create_templates(template_path);
    end
end
rec_options = struct('use_demo_mode', false, ...
                     'use_real_samples', true, ...
                     'verbose', true);
[plate_str, results, confidences] = char_recognize(char_imgs, template_path, rec_options);
fprintf('    识别结果: %s\n', plate_str);

% 5. 可视化——大图展示每一步
figure('Name', '字符识别诊断', 'NumberTitle', 'off', ...
    'Position', [50, 50, 1400, 900]);

% 5a. 原图 + 定位
subplot(3, 3, 1);
imshow(img); title('1. 原图', 'FontSize', 11);
if plate_rect(3) > 0 && plate_rect(4) > 0
    hold on;
    rectangle('Position', plate_rect, 'EdgeColor', 'r', 'LineWidth', 2);
    hold off;
end

subplot(3, 3, 2);
imshow(plate_img); title('2. 定位到的车牌', 'FontSize', 11);

% 5b. 显示分割出的每个原始字符
fprintf('\n--- 字符质量诊断 ---\n');
for i = 1:n_chars
    subplot(3, n_chars, n_chars + i);
    imshow(chars{i});
    [ch, cw] = size(chars{i});
    white_pct = mean(chars{i}(:)) * 100;

    title(sprintf('字符%d (%dx%d)\n白像素 %.0f%%', i, cw, ch, white_pct), ...
        'FontSize', 8);

    fprintf('  字符%d: 尺寸 %dx%d, 白像素占比 %.0f%%\n', i, cw, ch, white_pct);
    if white_pct < 5
        fprintf('    ⚠ 白像素太少！可能二值化有问题（字符为黑色背景）\n');
    elseif white_pct > 80
        fprintf('    ⚠ 白像素太多！可能二值化反转了\n');
    end
end

% 5c. 显示归一化后的字符 + 最佳匹配模板
template_path = fullfile(pwd, 'templates');
loaded = load(fullfile(template_path, 'template_index.mat'));
tmpl_h = loaded.template_index.height;
tmpl_w = loaded.template_index.width;

for i = 1:n_chars
    subplot(3, n_chars, 2*n_chars + i);

    % 并排显示输入字符和最佳匹配
    if ~isempty(results) && i <= length(results)
        best_char = results{i}.character;

        % 加载最佳匹配模板
        tmpl_file = '';
        candidates = dir(fullfile(template_path, '*.png'));
        for t = 1:length(candidates)
            [~, nm] = fileparts(candidates(t).name);
            parts = strsplit(nm, '_');
            if length(parts) >= 2 && strcmp(parts{2}, best_char)
                tmpl_file = fullfile(template_path, candidates(t).name);
                break;
            end
        end
    end

    % 显示归一化字符
    char_norm = compat('imresize', char_imgs{i}, [tmpl_h, tmpl_w]);
    if ~islogical(char_norm)
        char_norm = char_norm > 0.5;
    end

    % 确保白字黑底
    if mean(char_norm(:)) > 0.5
        char_norm = ~char_norm;
    end

    imshow(char_norm);
    title(sprintf('归一化 #%d → %s\nconf=%.0f%%', i, best_char, confidences(i)*100), ...
        'FontSize', 8);
end

fprintf('\n========================================\n');
fprintf('  诊断建议:\n');
fprintf('  - 查看"字符1-N"是否有清晰可辨的字符形状\n');
fprintf('  - 如果字符是纯黑/纯白一团 → 二值化阈值需要调整\n');
fprintf('  - 如果字符碎片化或模糊 → 预处理参数需要调整\n');
fprintf('  - 如果归一化后字符太小/太大 → 分割padding需要调整\n');
fprintf('========================================\n');
end
