function create_templates_from_samples(source_dir, save_path)
% create_templates_from_samples - 从annCh/annGray多样本平均生成高质量模板
%   读取annCh和annGray目录中的真实字符JPEG样本，
%   多张平均后生成一个高质量模板（比单张BMP模板鲁棒得多）
%
%   用法：
%     create_templates_from_samples('字符模板(4020)', 'templates');

if nargin < 1
    source_dir = fullfile(pwd, '字符模板(4020)');
end
if nargin < 2
    save_path = fullfile(pwd, 'templates');
end

if ~exist(source_dir, 'dir')
    error('源目录不存在: %s', source_dir);
end
if ~exist(save_path, 'dir')
    mkdir(save_path);
end

norm_h = 42;
norm_w = 24;

provinces = {
    '京','津','沪','渝',...
    '冀','豫','云','辽','黑','湘','皖','鲁','新','苏','浙','赣','鄂','桂','甘',...
    '晋','蒙','陕','吉','闽','贵','粤','青','藏','川','宁','琼' ...
    };

fprintf('========================================\n');
fprintf('  真实多样本平均模板生成器\n');
fprintf('  源目录: %s\n', source_dir);
fprintf('  方法: 多张样本平均 → 单个高质量模板\n');
fprintf('========================================\n\n');

annCh_dir = fullfile(source_dir, 'annCh');
annGray_dir = fullfile(source_dir, 'annGray');

% ===== 1. 省份模板（从annCh多样本平均） =====
fprintf('[1/3] 生成省份模板...\n');
prov_count = 0;
if exist(annCh_dir, 'dir')
    for i = 1:length(provinces)
        ch = provinces{i};
        % 找到对应的annCh目录
        dir_name = char_to_zh_dir(ch);
        if isempty(dir_name), continue; end

        samp_dir = fullfile(annCh_dir, dir_name);
        if ~exist(samp_dir, 'dir'), continue; end

        img_out = average_template_from_dir(samp_dir, norm_h, norm_w);
        if ~isempty(img_out)
            filename = fullfile(save_path, ['prov_' ch '.png']);
            imwrite(img_out, filename);
            prov_count = prov_count + 1;
            fprintf('  ✓ %s', ch);
            if mod(i, 8) == 0, fprintf('\n'); end
        else
            fprintf('  ✗ %s', ch);
            if mod(i, 8) == 0, fprintf('\n'); end
        end
    end
end
fprintf('\n  省份模板: %d/%d\n', prov_count, length(provinces));

% ===== 2. 数字模板（从annGray多样本平均） =====
fprintf('\n[2/3] 生成数字模板...\n');
digit_count = 0;
if exist(annGray_dir, 'dir')
    for i = 0:9
        ch = num2str(i);
        samp_dir = fullfile(annGray_dir, ch);
        if ~exist(samp_dir, 'dir'), continue; end

        img_out = average_template_from_dir(samp_dir, norm_h, norm_w);
        if ~isempty(img_out)
            filename = fullfile(save_path, ['digit_' ch '.png']);
            imwrite(img_out, filename);
            digit_count = digit_count + 1;
            fprintf('  ✓ %s', ch);
        else
            fprintf('  ✗ %s', ch);
        end
    end
end
fprintf('\n  数字模板: %d/10\n', digit_count);

% ===== 3. 字母模板（从annGray多样本平均） =====
fprintf('\n[3/3] 生成字母模板...\n');
letters = setdiff('A':'Z', ['I', 'O']);
letter_count = 0;
if exist(annGray_dir, 'dir')
    for i = 1:length(letters)
        ch = letters(i);
        samp_dir = fullfile(annGray_dir, ch);
        if ~exist(samp_dir, 'dir'), continue; end

        img_out = average_template_from_dir(samp_dir, norm_h, norm_w);
        if ~isempty(img_out)
            filename = fullfile(save_path, ['letter_' ch '.png']);
            imwrite(img_out, filename);
            letter_count = letter_count + 1;
            fprintf('  ✓ %s', ch);
            if mod(i, 10) == 0, fprintf('\n'); end
        else
            fprintf('  ✗ %s', ch);
            if mod(i, 10) == 0, fprintf('\n'); end
        end
    end
end
fprintf('\n  字母模板: %d/%d\n', letter_count, length(letters));

% ===== 4. 保存索引 =====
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
template_index.type = 'real_samples_avg';  % 标记来源

save(fullfile(save_path, 'template_index.mat'), 'template_index');
fprintf('模板索引已保存。\n');
end

% ===== 核心：多样本平均生成模板 =====
function img_out = average_template_from_dir(dir_path, out_h, out_w)
% 读取目录中所有JPEG样本，归一化后平均，生成一个高质量模板

img_files = dir(fullfile(dir_path, '*.jpg'));
if isempty(img_files)
    img_files = dir(fullfile(dir_path, '*.png'));
end
if isempty(img_files)
    img_files = dir(fullfile(dir_path, '*.bmp'));
end

n_files = length(img_files);
if n_files < 3
    img_out = [];
    return;
end

% 限制样本数（取质量最好的N张）
max_samples = min(n_files, 40);
% 随机采样或均匀采样
step = max(1, floor(n_files / max_samples));
indices = 1:step:n_files;
indices = indices(1:min(max_samples, length(indices)));

% 累加器（浮点）
accum = zeros(out_h, out_w);
valid_count = 0;

for idx = 1:length(indices)
    try
        img = imread(fullfile(dir_path, img_files(indices(idx)).name));

        % 转灰度
        if size(img, 3) == 3
            img = compat('rgb2gray', img);
        end

        % 二值化
        if ~islogical(img)
            level = compat('graythresh', img);
            bw = compat('im2bw', img, level);
        else
            bw = img;
        end

        % 确保白字黑底
        if mean(bw(:)) > 0.5, bw = ~bw; end

        % 去噪
        bw = compat('bwareaopen', bw, 5);

        % 提取字符区域
        [rows, cols] = find(bw);
        if isempty(rows), continue; end
        r1 = max(1, min(rows)-1); r2 = min(size(bw,1), max(rows)+1);
        c1 = max(1, min(cols)-1); c2 = min(size(bw,2), max(cols)+1);
        char_region = bw(r1:r2, c1:c2);

        % 归一化到目标尺寸
        [h, w] = size(char_region);
        if h < 3 || w < 2, continue; end

        scale = min(out_h/h, out_w/w) * 0.88;
        new_h = max(4, round(h*scale));
        new_w = max(3, round(w*scale));

        scaled = compat('imresize', logical(char_region), [new_h, new_w]);
        if ~islogical(scaled), scaled = scaled > 0.5; end

        % 居中放入画布
        canvas = false(out_h, out_w);
        y_off = max(1, floor((out_h-new_h)/2)+1);
        x_off = max(1, floor((out_w-new_w)/2)+1);
        y_end = min(out_h, y_off+new_h-1);
        x_end = min(out_w, x_off+new_w-1);
        canvas(y_off:y_end, x_off:x_end) = scaled(1:(y_end-y_off+1), 1:(x_end-x_off+1));

        % 累加
        accum = accum + double(canvas);
        valid_count = valid_count + 1;
    catch
        % 跳过损坏文件
    end
end

if valid_count < 3
    img_out = [];
    return;
end

% 平均 → 软二值化（> mean*0.6 → 1）
avg = accum / valid_count;
thresh = mean(avg(avg > 0.01)) * 0.6;
if isnan(thresh) || thresh < 0.05, thresh = 0.1; end
img_out = avg > thresh;

% 确保非空
if sum(img_out(:)) < 5
    img_out = [];
end
end

% ===== 中文字符 → annCh目录名映射 =====
function dir_name = char_to_zh_dir(ch)
persistent zh_rev_map;
if isempty(zh_rev_map)
    zh_rev_map = containers.Map();
    zh_rev_map('京') = 'zh_jing';  zh_rev_map('津') = 'zh_jin';
    zh_rev_map('沪') = 'zh_hu';    zh_rev_map('渝') = 'zh_yu';
    zh_rev_map('冀') = 'zh_ji';    zh_rev_map('豫') = 'zh_yu1';
    zh_rev_map('云') = 'zh_yun';   zh_rev_map('辽') = 'zh_liao';
    zh_rev_map('黑') = 'zh_hei';   zh_rev_map('湘') = 'zh_xiang';
    zh_rev_map('皖') = 'zh_wan';   zh_rev_map('鲁') = 'zh_lu';
    zh_rev_map('新') = 'zh_xin';   zh_rev_map('苏') = 'zh_su';
    zh_rev_map('浙') = 'zh_zhe';   zh_rev_map('赣') = 'zh_gan';
    zh_rev_map('鄂') = 'zh_e';     zh_rev_map('桂') = 'zh_gui';
    zh_rev_map('甘') = 'zh_gan1';  zh_rev_map('晋') = 'zh_sx';
    zh_rev_map('蒙') = 'zh_meng';  zh_rev_map('陕') = 'zh_shan';
    zh_rev_map('吉') = 'zh_jl';    zh_rev_map('闽') = 'zh_min';
    zh_rev_map('贵') = 'zh_gui1';  zh_rev_map('粤') = 'zh_yue';
    zh_rev_map('青') = 'zh_qing';  zh_rev_map('藏') = 'zh_zang';
    zh_rev_map('川') = 'zh_cuan';  zh_rev_map('宁') = 'zh_ning';
    zh_rev_map('琼') = 'zh_qiong';
end

if zh_rev_map.isKey(ch)
    dir_name = zh_rev_map(ch);
else
    dir_name = '';
end
end
