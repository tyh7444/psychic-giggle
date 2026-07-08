function create_templates_from_real(source_dir, save_path)
% create_templates_from_real - 从真实字符模板(4020)生成模板库
%   读取字符模板(4020)目录中的BMP字符图像，
%   通过完整处理管道（灰度化→增强→二值化→归一化）生成模板库
%
%   与create_templates.m的区别：
%     - create_templates.m: 用字体渲染合成字符（可能与真实车牌字符有差异）
%     - 本函数: 直接使用真实车牌字符的BMP图像
%
%   用法：
%     create_templates_from_real('字符模板(4020)', 'templates');
%     create_templates_from_real;  % 使用默认路径

if nargin < 1
    source_dir = fullfile(pwd, '字符模板(4020)');
end
if nargin < 2
    save_path = fullfile(pwd, 'templates');
end

if ~exist(source_dir, 'dir')
    error('create_templates_from_real: 源目录不存在: %s', source_dir);
end
if ~exist(save_path, 'dir')
    mkdir(save_path);
end

% 模板输出尺寸（与char_segment归一化尺寸一致）
norm_h = 42;
norm_w = 24;

% 省份简称列表（31个）
provinces = {
    '京','津','沪','渝',...
    '冀','豫','云','辽','黑','湘','皖','鲁','新','苏','浙','赣','鄂','桂','甘',...
    '晋','蒙','陕','吉','闽','贵','粤','青','藏','川','宁','琼' ...
    };

fprintf('========================================\n');
fprintf('  真实字符模板库生成器\n');
fprintf('  源目录: %s\n', source_dir);
fprintf('  输出目录: %s\n', save_path);
fprintf('========================================\n\n');

% ===== 检查源目录中可用的字符 =====
fprintf('扫描源目录中的字符文件...\n');
available_chars = containers.Map();
bmp_files = dir(fullfile(source_dir, '*.bmp'));
for i = 1:length(bmp_files)
    [~, name] = fileparts(bmp_files(i).name);
    if length(name) == 1
        available_chars(name) = fullfile(source_dir, bmp_files(i).name);
    end
end
fprintf('  找到 %d 个字符BMP文件\n', available_chars.Count);

% ===== 1. 生成省份模板 =====
fprintf('\n[1/3] 生成省份简称模板（目标31个）...\n');
prov_count = 0;
for i = 1:length(provinces)
    ch = provinces{i};
    if available_chars.isKey(ch)
        bmp_path = available_chars(ch);
        img_out = process_char_bmp(bmp_path, norm_h, norm_w);
        filename = fullfile(save_path, ['prov_' ch '.png']);
        imwrite(img_out, filename);
        prov_count = prov_count + 1;
        fprintf('  ✓ %s', ch);
        if mod(i, 8) == 0, fprintf('\n'); end
    else
        fprintf('  ✗ %s(缺失)', ch);
        if mod(i, 8) == 0, fprintf('\n'); end
    end
end
fprintf('\n  省份模板: %d/%d 完成\n', prov_count, length(provinces));

% ===== 2. 生成数字模板 =====
fprintf('\n[2/3] 生成数字模板（目标10个）...\n');
digit_count = 0;
for i = 0:9
    ch = num2str(i);
    if available_chars.isKey(ch)
        bmp_path = available_chars(ch);
        img_out = process_char_bmp(bmp_path, norm_h, norm_w);
        filename = fullfile(save_path, ['digit_' ch '.png']);
        imwrite(img_out, filename);
        digit_count = digit_count + 1;
        fprintf('  ✓ %s', ch);
    else
        fprintf('  ✗ %s(缺失)', ch);
    end
end
fprintf('\n  数字模板: %d/10 完成\n', digit_count);

% ===== 3. 生成字母模板 =====
fprintf('\n[3/3] 生成字母模板（目标24个，不含I/O）...\n');
letters = setdiff('A':'Z', ['I', 'O']);
letter_count = 0;
for i = 1:length(letters)
    ch = letters(i);
    if available_chars.isKey(ch)
        bmp_path = available_chars(ch);
        img_out = process_char_bmp(bmp_path, norm_h, norm_w);
        filename = fullfile(save_path, ['letter_' ch '.png']);
        imwrite(img_out, filename);
        letter_count = letter_count + 1;
        fprintf('  ✓ %s', ch);
        if mod(i, 10) == 0, fprintf('\n'); end
    else
        fprintf('  ✗ %s(缺失)', ch);
        if mod(i, 10) == 0, fprintf('\n'); end
    end
end
fprintf('\n  字母模板: %d/%d 完成\n', letter_count, length(letters));

% ===== 4. 保存模板索引 =====
total = prov_count + digit_count + letter_count;
fprintf('\n========================================\n');
fprintf('  模板库生成完毕！共 %d 个模板\n', total);
fprintf('========================================\n');

template_index = struct();
template_index.provinces = provinces;
template_index.digits = arrayfun(@num2str, 0:9, 'UniformOutput', false);
template_index.letters = arrayfun(@(c) c, letters, 'UniformOutput', false);
template_index.all_chars = [provinces, template_index.digits, template_index.letters];
template_index.height = norm_h;
template_index.width = norm_w;
template_index.source = source_dir;
template_index.type = 'real_bmp';  % 标记模板来源

save(fullfile(save_path, 'template_index.mat'), 'template_index');
fprintf('模板索引已保存到: %s\n', fullfile(save_path, 'template_index.mat'));

% ===== 5. 缺失字符诊断 =====
if prov_count < 31 || digit_count < 10 || letter_count < 24
    fprintf('\n⚠ 注意：部分字符缺失！\n');
    if digit_count < 10
        fprintf('  缺失的数字: ');
        for i = 0:9
            if ~available_chars.isKey(num2str(i))
                fprintf('%d ', i);
            end
        end
        fprintf('\n');
    end
    if letter_count < 24
        fprintf('  缺失的字母: ');
        for i = 1:length(letters)
            if ~available_chars.isKey(letters(i))
                fprintf('%c ', letters(i));
            end
        end
        fprintf('\n');
    end
    if prov_count < 31
        fprintf('  缺失的省份: ');
        for i = 1:length(provinces)
            if ~available_chars.isKey(provinces{i})
                fprintf('%s ', provinces{i});
            end
        end
        fprintf('\n');
    end
    fprintf('  缺失字符将导致识别时无法匹配，请补充对应BMP文件。\n');
end
end

% ===== 核心函数：处理单个字符BMP =====
function img_out = process_char_bmp(bmp_path, out_h, out_w)
% process_char_bmp - 读取BMP字符图像，通过管道处理为模板
%
%   处理流程：
%   1. 读取BMP → 灰度 → 二值化（确保与测试字符一致的白字黑底）
%   2. 去除小面积噪声
%   3. 提取字符区域（裁剪空白边缘）
%   4. 保持宽高比缩放到目标尺寸（letterboxing）
%
%   注意：BMP文件可能很小（~20x20），需特殊处理避免过度腐蚀

try
    % --- 步骤1：读取BMP ---
    bmp_img = imread(bmp_path);

    % --- 步骤2：转换为二值图像 ---
    if size(bmp_img, 3) == 3
        bmp_gray = compat('rgb2gray', bmp_img);
    else
        bmp_gray = bmp_img;
    end

    [h_raw, w_raw] = size(bmp_gray);
    is_tiny = (h_raw <= 30 && w_raw <= 30);

    if islogical(bmp_gray)
        bw = bmp_gray;
    else
        bmp_d = double(bmp_gray);

        if is_tiny
            % 小图像：简单阈值（取中间值），避免graythresh在样本太少时不准
            th = mean(bmp_d(:)) + 0.3 * std(double(bmp_d(:)));
            th = max(min(th, 220), 35);
            bw = bmp_d > th;
        else
            % 大图像：使用Otsu阈值
            level = compat('graythresh', bmp_gray);
            bw = compat('im2bw', bmp_gray, level);
        end
    end

    % 确保白字(1)黑底(0)
    if mean(bw(:)) > 0.5
        bw = ~bw;
    end

    % 去小面积噪声（小图像用更小阈值）
    min_area = 3;
    bw = compat('bwareaopen', bw, min_area);

    % --- 步骤3：提取字符区域 ---
    [rows, cols] = find(bw);
    if isempty(rows)
        img_out = false(out_h, out_w);
        return;
    end

    r1 = max(1, min(rows) - 1);
    r2 = min(h_raw, max(rows) + 1);
    c1 = max(1, min(cols) - 1);
    c2 = min(w_raw, max(cols) + 1);

    char_region = bw(r1:r2, c1:c2);

    % --- 步骤4：缩放到目标尺寸（letterboxing）---
    [h, w] = size(char_region);
    if h < 2 || w < 2
        img_out = false(out_h, out_w);
        return;
    end

    % 计算缩放比例（保持宽高比）
    margin = 0.85;
    scale = min(out_h / h, out_w / w) * margin;

    new_h = max(4, round(h * scale));
    new_w = max(3, round(w * scale));

    % 缩放
    scaled = compat('imresize', logical(char_region), [new_h, new_w]);
    if ~islogical(scaled)
        scaled = scaled > 0.5;
    end

    % 居中放入目标画布
    img_out = false(out_h, out_w);
    y_off = max(1, floor((out_h - new_h) / 2) + 1);
    x_off = max(1, floor((out_w - new_w) / 2) + 1);
    y_end = min(out_h, y_off + new_h - 1);
    x_end = min(out_w, x_off + new_w - 1);
    img_out(y_off:y_end, x_off:x_end) = ...
        scaled(1:(y_end-y_off+1), 1:(x_end-x_off+1));

    img_out = logical(img_out);

catch err
    warning('处理 %s 失败: %s，使用空白模板', bmp_path, err.message);
    img_out = false(out_h, out_w);
end
end
