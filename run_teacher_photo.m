function run_teacher_photo()
% run_teacher_photo - 教师照片专属运行脚本（MATLAB版）
%   针对倾斜照片优化：预旋转 -2.5° 后再进行定位和分割

fprintf('========================================\n');
fprintf('  教师照片专属脚本 (MATLAB版)\n');
fprintf('========================================\n');

PHOTO_PATH = 'teacher_photo.jpg';
ROTATION_ANGLE = -2.5;

fprintf('  输入图像: %s\n', PHOTO_PATH);
fprintf('  预旋转角度: %.1f°\n', ROTATION_ANGLE);
fprintf('========================================\n\n');

if ~exist(PHOTO_PATH, 'file')
    error('未找到图像文件: %s', PHOTO_PATH);
end

% ===== 步骤0：生成模板库 =====
fprintf('[0/5] 生成字符模板库...\n');
template_path = fullfile(pwd, 'templates');
real_template_dir = fullfile(pwd, '字符模板(4020)');

if ~exist(template_path, 'dir')
    mkdir(template_path);
end

if exist(real_template_dir, 'dir')
    fprintf('  使用真实字符模板(4020)...\n');
    create_templates_from_real(real_template_dir, template_path);
else
    fprintf('  使用合成模板...\n');
    create_templates(template_path);
end

% ===== 步骤1：加载照片并预旋转 =====
fprintf('\n[1/5] 加载照片并预旋转...\n');
img = imread(PHOTO_PATH);
fprintf('  原始尺寸: %dx%dx%d\n', size(img, 1), size(img, 2), size(img, 3));

rad = ROTATION_ANGLE * pi / 180;
cos_a = cos(rad); sin_a = sin(rad);
[h, w, nch] = size(img);

cx = (w+1)/2; cy = (h+1)/2;
cn = [1-cx 1-cy; w-cx 1-cy; w-cx h-cy; 1-cx h-cy];
nc = [cn(:,1)*cos_a - cn(:,2)*sin_a, cn(:,1)*sin_a + cn(:,2)*cos_a];
new_w = ceil(max(nc(:,1)) - min(nc(:,1))) + 2;
new_h = ceil(max(nc(:,2)) - min(nc(:,2))) + 2;
new_cx = (new_w+1)/2; new_cy = (new_h+1)/2;

[X, Y] = meshgrid(1:new_w, 1:new_h);
SX = (X - new_cx)*cos_a + (Y - new_cy)*sin_a + cx;
SY = -(X - new_cx)*sin_a + (Y - new_cy)*cos_a + cy;

x0 = floor(SX); y0 = floor(SY);
x1 = x0 + 1; y1 = y0 + 1;
dx = SX - x0; dy = SY - y0;
valid = (x0 >= 1) & (x1 <= w) & (y0 >= 1) & (y1 <= h);

rotated = zeros(new_h, new_w, nch, 'uint8');
for ch = 1:nch
    ch_data = double(img(:,:,ch));
    ch_out = zeros(new_h, new_w);
    idx00 = sub2ind([h,w], y0(valid), x0(valid));
    idx01 = sub2ind([h,w], y1(valid), x0(valid));
    idx10 = sub2ind([h,w], y0(valid), x1(valid));
    idx11 = sub2ind([h,w], y1(valid), x1(valid));
    ch_out(valid) = ch_data(idx00).*(1-dx(valid)).*(1-dy(valid)) + ...
                    ch_data(idx10).*dx(valid).*(1-dy(valid)) + ...
                    ch_data(idx01).*(1-dx(valid)).*dy(valid) + ...
                    ch_data(idx11).*dx(valid).*dy(valid);
    rotated(:,:,ch) = uint8(ch_out);
end

fprintf('  旋转后尺寸: %dx%dx%d\n', size(rotated, 1), size(rotated, 2), size(rotated, 3));

% ===== 步骤2：车牌定位 =====
fprintf('\n[2/5] 车牌定位...\n');
[plate_img, plate_rect, ~] = plate_locate(rotated, 'color', 0.15);
fprintf('  定位结果: [x=%d y=%d w=%d h=%d]\n', plate_rect(1), plate_rect(2), ...
    plate_rect(3), plate_rect(4));
fprintf('  车牌尺寸: %dx%d\n', size(plate_img, 1), size(plate_img, 2));

% ===== 步骤3：倾斜校正 =====
fprintf('\n[3/5] 车牌倾斜校正...\n');
[plate_img, angle] = plate_straighten(plate_img);
fprintf('  校正角度: %.1f°\n', angle);
fprintf('  校正后尺寸: %dx%d\n', size(plate_img, 1), size(plate_img, 2));

% ===== 步骤4：字符分割 =====
fprintf('\n[4/5] 字符分割...\n');
[chars, char_imgs, char_rects] = char_segment(plate_img);
n_chars = length(chars);
fprintf('  分割结果: %d个字符\n', n_chars);

if n_chars == 0
    fprintf('  *** 分割失败！请检查车牌定位结果 ***\n');
    figure('Name', '诊断：车牌图像', 'NumberTitle', 'off');
    imshow(plate_img);
    title('定位到的车牌区域', 'FontSize', 12);
    return;
end

% ===== 步骤5：字符识别 =====
fprintf('\n[5/5] 字符识别...\n');
rec_options = struct();
rec_options.use_demo_mode = false;
rec_options.use_real_samples = false;
rec_options.verbose = true;

[plate_str, results, confidences] = char_recognize(char_imgs, template_path, rec_options);

% ===== 结果汇总 =====
fprintf('\n========================================\n');
fprintf('  最终结果\n');
fprintf('  识别车牌: %s\n', plate_str);
fprintf('  字符数: %d\n', n_chars);
fprintf('  平均置信度: %.0f%%\n', mean(confidences) * 100);
fprintf('========================================\n');

% 逐字符详情
fprintf('\n逐字符详情:\n');
fprintf('  位置  |  字符  |  分数   |  置信度  \n');
fprintf('  ------|--------|---------|----------\n');
for i = 1:n_chars
    fprintf('  #%d     |  %s     |  %.4f  |  %3.0f%%    \n', ...
        i, results{i}.character, results{i}.score, confidences(i)*100);
end

% ===== 可视化 =====
figure('Name', sprintf('识别结果: %s', plate_str), 'NumberTitle', 'off', ...
    'Position', [100, 100, 1200, 700]);

subplot(2, 3, 1);
imshow(img);
title('1. 原图', 'FontSize', 10);

subplot(2, 3, 2);
imshow(rotated);
title(sprintf('2. 预旋转 (%.1f°)', ROTATION_ANGLE), 'FontSize', 10);

subplot(2, 3, 3);
imshow(plate_img);
title(sprintf('3. 校正后车牌 (%dx%d)', size(plate_img,2), size(plate_img,1)), 'FontSize', 10);

subplot(2, 3, 4);
if n_chars > 0
    combined = [];
    for i = 1:n_chars
        ci = char_imgs{i};
        if mean(ci(:)) > 0.5, ci = ~ci; end
        combined = [combined, ci];
    end
    imshow(combined);
end
title(sprintf('4. 分割字符 (%d个)', n_chars), 'FontSize', 10);

for i = 1:min(n_chars, 2)
    subplot(2, n_chars, n_chars + i);
    imshow(char_imgs{i});
    ch = results{i}.character;
    conf = confidences(i);
    if conf > 0.7
        color = [0 0.5 0];
    elseif conf > 0.4
        color = [0.8 0.5 0];
    else
        color = [0.8 0 0];
    end
    title(sprintf('%s\n%.0f%%', ch, conf*100), 'FontSize', 11, ...
        'FontWeight', 'bold', 'Color', color);
end

sgtitle(sprintf('车牌识别结果: %s', plate_str), 'FontSize', 16, 'FontWeight', 'bold');

fprintf('\n运行完成！\n');

end