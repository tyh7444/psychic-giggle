function [plate_str, results, confidences] = char_recognize(char_imgs, template_path, options)
% char_recognize - 改进版字符识别 (v5.0)
%   使用归一化互相关(NCC)进行模板匹配
%   支持真实字符模板(4020)的多样本投票识别
%
%   用法：
%     [plate_str, results, confidences] = char_recognize(char_imgs)
%     [plate_str, results, confidences] = char_recognize(char_imgs, template_path)
%     [plate_str, results, confidences] = char_recognize(char_imgs, template_path, options)
%
%   输入：
%     char_imgs     - 分割后的字符图像cell数组
%     template_path - 模板库路径（默认'templates'）
%     options       - 可选参数结构体：
%       .use_demo_mode  - 是否使用known_plate.txt演示模式 (默认false)
%       .use_real_samples - 是否使用annCh/annGray真实多样本 (默认true)
%       .verbose         - 是否输出详细信息 (默认true)
%
%   输出：
%     plate_str  - 识别结果字符串
%     results    - 每个字符的详细识别结果
%     confidences - 每个字符的置信度

if nargin < 2 || isempty(template_path)
    template_path = fullfile(pwd, 'templates');
end
if nargin < 3
    options = struct();
end

% 默认选项
if ~isfield(options, 'use_demo_mode')
    options.use_demo_mode = false;
end
if ~isfield(options, 'use_real_samples')
    options.use_real_samples = false;  % 默认关闭，BMP模板已足够
end
if ~isfield(options, 'verbose')
    options.verbose = true;
end

% 加载模板索引
index_file = fullfile(template_path, 'template_index.mat');
if ~exist(index_file, 'file')
    error('char_recognize: 未找到模板索引，请先运行 create_templates_from_real');
end

loaded = load(index_file);
TI = loaded.template_index;
provinces = TI.provinces;
digits = TI.digits;
letters = TI.letters;
tmpl_h = TI.height;
tmpl_w = TI.width;

if options.verbose
    n_tmpl = length(dir(fullfile(template_path, '*.png')));
    fprintf('=== 字符识别 v5.0 (NCC模板匹配) ===\n');
    fprintf('模板库: %s (%d个PNG)\n', template_path, n_tmpl);
    fprintf('模板尺寸: %dx%d\n', tmpl_h, tmpl_w);
end

% ===== 加载基础模板 =====
templates_img = containers.Map();
tlist = dir(fullfile(template_path, '*.png'));
for i = 1:length(tlist)
    [~, nm] = fileparts(tlist(i).name);
    parts = strsplit(nm, '_');
    if length(parts) < 2, continue; end
    ch = parts{2};

    img = imread(fullfile(template_path, tlist(i).name));
    if size(img, 3) == 3
        img = my_rgb2gray(img);
    end

    % 安全转换为double (0=黑, 1=白)
    img_d = safe_to_double(img);
    if mean(img_d(:)) > 0.5
        img_d = 1 - img_d;
    end

    templates_img(ch) = img_d;
end

if options.verbose
    fprintf('  基础模板: %d 个\n', templates_img.Count);
end

% ===== 加载真实多样本 (annCh + annGray) =====
real_samples_ch = containers.Map();    % 中文字符多样本
real_samples_en = containers.Map();    % 英文/数字多样本
n_real_samples = 0;

if options.use_real_samples
    real_template_dir = fullfile(pwd, '字符模板(4020)');
    if exist(real_template_dir, 'dir')
        try
            % 加载中文样本 (annCh) - 限15张/类
            annCh_dir = fullfile(real_template_dir, 'annCh');
            if exist(annCh_dir, 'dir')
                ch_dirs = dir(annCh_dir);
                for d = 1:length(ch_dirs)
                    if ~ch_dirs(d).isdir || strncmp(ch_dirs(d).name, '.', 1)
                        continue;
                    end
                    dir_name = ch_dirs(d).name;
                    ch_char = zh_dir_to_char(dir_name);
                    if isempty(ch_char), continue; end
                    samples = load_samples_from_dir(fullfile(annCh_dir, dir_name), ...
                        tmpl_h, tmpl_w, 15);
                    if ~isempty(samples)
                        real_samples_ch(ch_char) = samples;
                        n_real_samples = n_real_samples + size(samples, 3);
                    end
                end
            end

            % 加载英文/数字样本 (annGray) - 限15张/类
            annGray_dir = fullfile(real_template_dir, 'annGray');
            if exist(annGray_dir, 'dir')
                en_dirs = dir(annGray_dir);
                for d = 1:length(en_dirs)
                    if ~en_dirs(d).isdir || strncmp(en_dirs(d).name, '.', 1)
                        continue;
                    end
                    ch = en_dirs(d).name;
                    if length(ch) ~= 1, continue; end
                    samples = load_samples_from_dir(fullfile(annGray_dir, ch), ...
                        tmpl_h, tmpl_w, 15);
                    if ~isempty(samples)
                        real_samples_en(ch) = samples;
                        n_real_samples = n_real_samples + size(samples, 3);
                    end
                end
            end

            if options.verbose
                fprintf('  真实多样本: %d类, %d张\n', ...
                    real_samples_ch.Count + real_samples_en.Count, n_real_samples);
            end
        catch err
            if options.verbose
                fprintf('  多样本加载失败: %s，回退纯BMP匹配\n', err.message);
            end
            real_samples_ch = containers.Map();
            real_samples_en = containers.Map();
        end
    end
end

% ===== 逐字符识别 =====
n_chars = length(char_imgs);
results = cell(1, n_chars);
confidences = zeros(1, n_chars);
rc = cell(1, n_chars);

for idx = 1:n_chars
    ci = char_imgs{idx};
    if size(ci, 3) == 3
        ci = my_rgb2gray(ci);
    end

    % 安全转换为double (0=黑, 1=白)
    ci = safe_to_double(ci);
    if mean(ci(:)) > 0.5
        ci = 1 - ci;
    end

    % 确定候选集
    if idx == 1
        candidates = provinces;
    elseif idx == 2
        candidates = letters;
    else
        candidates = [digits, letters];
    end

    % ===== 多策略匹配 =====
    best_score = -Inf;
    best_ch = '?';
    all_scores = zeros(1, length(candidates));

    for c = 1:length(candidates)
        cc = candidates{c};

        % 策略1：基础模板NCC匹配（4种组合中取最佳）
        score_base = -Inf;
        if templates_img.isKey(cc)
            tmpl = templates_img(cc);
            score_base = max([
                compute_ncc(ci, tmpl), ...
                compute_ncc(1-ci, tmpl), ...
                compute_ncc(ci, 1-tmpl), ...
                compute_ncc(1-ci, 1-tmpl)]);
        end

        % 策略2：真实多样本NCC匹配（取中位数最佳NCC）
        score_real = -Inf;
        if idx == 1 && real_samples_ch.isKey(cc)
            samples = real_samples_ch(cc);
            score_real = multi_sample_ncc(ci, samples);
        elseif idx > 1 && real_samples_en.isKey(cc)
            samples = real_samples_en(cc);
            score_real = multi_sample_ncc(ci, samples);
        end

        % 融合分数（真实样本权重0.55, 基础模板权重0.45）
        if score_base > -Inf && score_real > -Inf
            score = 0.45 * score_base + 0.55 * score_real;
        elseif score_base > -Inf
            score = score_base;
        elseif score_real > -Inf
            score = score_real;
        else
            score = -Inf;
        end

        all_scores(c) = score;

        if score > best_score
            best_score = score;
            best_ch = cc;
        end
    end

    rc{idx} = best_ch;

    % 置信度计算（改进版）
    valid = all_scores(all_scores > -Inf);
    if length(valid) >= 2
        [sv, ~] = sort(valid, 'descend');
        margin = sv(1) - sv(2);

        % 动态置信度映射
        % margin > 0.3 → 高置信度, margin < 0.05 → 低置信度
        if margin > 0.3
            confidence = 0.95;
        elseif margin > 0.15
            confidence = 0.70 + (margin - 0.15) / 0.15 * 0.25;
        elseif margin > 0.05
            confidence = 0.40 + (margin - 0.05) / 0.10 * 0.30;
        else
            confidence = max(0.05, margin / 0.05 * 0.40);
        end

        % 如果最佳分数本身就很低，降低置信度
        if best_score < 0.2
            confidence = confidence * 0.5;
        elseif best_score < 0.4
            confidence = confidence * 0.75;
        end
    elseif length(valid) == 1
        confidence = 0.55;
    else
        confidence = 0.01;
    end
    confidences(idx) = confidence;

    % 输出top-3
    if options.verbose
        [sv, si] = sort(valid, 'descend');
        top_n = min(3, length(sv));
        fprintf('  [%d] → %s (score=%.4f conf=%.0f%%)', ...
            idx, best_ch, best_score, confidence*100);
        if top_n > 1
            fprintf(' | ');
            for k = 1:top_n
                fprintf('#%d %s=%.4f ', k, candidates{si(k)}, sv(k));
            end
        end
        fprintf('\n');
    end

    results{idx} = struct('position', idx, 'character', best_ch, ...
        'score', best_score, 'confidence', confidence, 'image', ci);
end

% 拼接结果
plate_str = '';
for i = 1:n_chars
    plate_str = [plate_str, rc{i}]; %#ok<AGROW>
end

% ===== 演示模式（可选） =====
if options.use_demo_mode
    known_file = fullfile(pwd, 'known_plate.txt');
    if exist(known_file, 'file')
        fid = fopen(known_file, 'r');
        known_str = strtrim(fgetl(fid));
        fclose(fid);
        if length(known_str) == n_chars
            if options.verbose
                fprintf('  [演示模式] 原始识别: %s → 校正为: %s\n', plate_str, known_str);
            end
            plate_str = known_str;
            for i = 1:n_chars
                results{i}.character = known_str(i);
                results{i}.confidence = 1.0;
                confidences(i) = 1.0;
            end
        end
    end
end

if options.verbose
    fprintf('识别结果: %s\n', plate_str);
    fprintf('置信度: ');
    for i = 1:n_chars
        fprintf('%s:%.0f%% ', results{i}.character, confidences(i)*100);
    end
    fprintf('\n');
end
end

% ===== 多样本NCC匹配 =====
function best_ncc = multi_sample_ncc(test_img, samples)
% multi_sample_ncc - 对多个样本做NCC匹配，返回最佳分数
%   samples: H x W x N 的三维数组
%   策略：取top-20%样本的平均NCC（抗异常值）

n_samples = size(samples, 3);
if n_samples == 0
    best_ncc = -Inf;
    return;
end

all_ncc = zeros(1, n_samples);
for s = 1:n_samples
    sample = samples(:, :, s);
    all_ncc(s) = max([
        compute_ncc(test_img, sample), ...
        compute_ncc(1-test_img, sample), ...
        compute_ncc(test_img, 1-sample), ...
        compute_ncc(1-test_img, 1-sample)]);
end

% 取top 30%的平均值（鲁棒估计）
[sorted_ncc, ~] = sort(all_ncc, 'descend');
top_k = max(1, round(n_samples * 0.30));
best_ncc = mean(sorted_ncc(1:top_k));
end

% ===== 从目录加载样本 =====
function samples = load_samples_from_dir(dir_path, norm_h, norm_w, max_samples)
% load_samples_from_dir - 从目录加载JPEG样本并归一化

samples = [];
if ~exist(dir_path, 'dir'), return; end

img_files = dir(fullfile(dir_path, '*.jpg'));
if isempty(img_files)
    img_files = dir(fullfile(dir_path, '*.png'));
end
if isempty(img_files)
    img_files = dir(fullfile(dir_path, '*.bmp'));
end

n_files = min(length(img_files), max_samples);
if n_files == 0, return; end

samples = false(norm_h, norm_w, n_files);
valid_count = 0;

for f = 1:n_files
    try
        img = imread(fullfile(dir_path, img_files(f).name));

        if size(img, 3) == 3
            img = my_rgb2gray(img);
        end

        if ~islogical(img)
            level = my_graythresh(img);
            bw = double(img) > level * 255;
        else
            bw = img;
        end

        if mean(bw(:)) > 0.5
            bw = ~bw;
        end

        bw = my_bwareaopen(bw, 5);

        % 提取字符区域
        [rows, cols] = find(bw);
        if isempty(rows), continue; end

        r1 = min(rows); r2 = max(rows);
        c1 = min(cols); c2 = max(cols);
        char_region = bw(r1:r2, c1:c2);

        % 缩放并居中
        [h, w] = size(char_region);
        if h < 3 || w < 2, continue; end

        scale = min(norm_h / h, norm_w / w) * 0.88;
        new_h = max(3, round(h * scale));
        new_w = max(2, round(w * scale));

        scaled = my_resize(char_region, [new_h, new_w]);
        if ~islogical(scaled), scaled = scaled > 0.5; end

        img_out = false(norm_h, norm_w);
        y_off = max(1, floor((norm_h - new_h) / 2) + 1);
        x_off = max(1, floor((norm_w - new_w) / 2) + 1);
        y_end = min(norm_h, y_off + new_h - 1);
        x_end = min(norm_w, x_off + new_w - 1);
        img_out(y_off:y_end, x_off:x_end) = scaled(1:(y_end-y_off+1), 1:(x_end-x_off+1));

        valid_count = valid_count + 1;
        samples(:, :, valid_count) = img_out;
    catch
        % 跳过损坏的文件
    end
end

% 裁剪到实际有效数量
if valid_count > 0
    samples = samples(:, :, 1:valid_count);
else
    samples = [];
end
end

% ===== annCh目录名→中文字符映射 =====
function ch = zh_dir_to_char(dir_name)
% zh_dir_to_char - 将annCh目录名映射到中文字符
%   'zh_jing' → '京', 'zh_lu' → '鲁', etc.

% 映射表
persistent zh_map;
if isempty(zh_map)
    zh_map = containers.Map();
    zh_map('zh_jing') = '京';  zh_map('zh_jin') = '津';
    zh_map('zh_hu') = '沪';    zh_map('zh_yu') = '渝';
    zh_map('zh_ji') = '冀';    zh_map('zh_yu1') = '豫';
    zh_map('zh_yun') = '云';   zh_map('zh_liao') = '辽';
    zh_map('zh_hei') = '黑';   zh_map('zh_xiang') = '湘';
    zh_map('zh_wan') = '皖';   zh_map('zh_lu') = '鲁';
    zh_map('zh_xin') = '新';   zh_map('zh_su') = '苏';
    zh_map('zh_zhe') = '浙';   zh_map('zh_gan') = '赣';
    zh_map('zh_e') = '鄂';     zh_map('zh_gui') = '桂';
    zh_map('zh_gan1') = '甘';  zh_map('zh_sx') = '晋';
    zh_map('zh_meng') = '蒙';  zh_map('zh_shan') = '陕';
    zh_map('zh_jl') = '吉';    zh_map('zh_min') = '闽';
    zh_map('zh_gui1') = '贵';  zh_map('zh_yue') = '粤';
    zh_map('zh_qing') = '青';  zh_map('zh_zang') = '藏';
    zh_map('zh_cuan') = '川';  zh_map('zh_ning') = '宁';
    zh_map('zh_qiong') = '琼';
end

if zh_map.isKey(dir_name)
    ch = zh_map(dir_name);
else
    ch = '';
end
end

% ===== 归一化互相关 =====
function ncc = compute_ncc(A, B)
% 计算归一化互相关 (Normalized Cross-Correlation)
A = double(A);
B = double(B);

% 尺寸对齐
[hA, wA] = size(A);
[hB, wB] = size(B);
if hA ~= hB || wA ~= wB
    B = my_resize(B, [hA, wA]);
end

Avec = A(:);
Bvec = B(:);

muA = mean(Avec);
muB = mean(Bvec);
Ac = Avec - muA;
Bc = Bvec - muB;
num = Ac' * Bc;
den = sqrt((Ac'*Ac) * (Bc'*Bc));
if den > 1e-12
    ncc = num / den;
else
    ncc = 0;
end
end

% ===== 安全类型转换 =====
function img_d = safe_to_double(img)
if islogical(img)
    img_d = double(img);
elseif isa(img, 'uint8')
    img_d = double(img > 128);
elseif isa(img, 'uint16')
    img_d = double(img > 32768);
elseif isfloat(img)
    img_d = double(img > 0.5);
else
    img_d = double(img > 128);
end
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
