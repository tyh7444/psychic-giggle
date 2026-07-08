function quick_verify()
% quick_verify - 快速验证系统是否正常工作
%   生成模板 → 合成测试 → 全流程验证

fprintf('========================================\n');
fprintf('  系统快速验证\n');
fprintf('========================================\n\n');

% 验证字符模板目录
real_tmpl = fullfile(pwd, '字符模板(4020)');
if exist(real_tmpl, 'dir')
    fprintf('[✓] 字符模板(4020)目录存在\n');

    % 统计BMP文件
    bmps = dir(fullfile(real_tmpl, '*.bmp'));
    fprintf('    BMP模板: %d个\n', length(bmps));

    % 统计annCh目录
    annCh = dir(fullfile(real_tmpl, 'annCh'));
    annCh_dirs = annCh([annCh.isdir] & ~strncmp({annCh.name}, '.', 1));
    fprintf('    annCh中文字符类: %d个\n', length(annCh_dirs));

    % 统计annGray目录
    annGray = dir(fullfile(real_tmpl, 'annGray'));
    annGray_dirs = annGray([annGray.isdir] & ~strncmp({annGray.name}, '.', 1));
    fprintf('    annGray字符类: %d个\n', length(annGray_dirs));
else
    fprintf('[✗] 字符模板(4020)目录不存在！\n');
    fprintf('    请将模板文件放到: %s\n', fullfile(pwd, '字符模板(4020)'));
    return;
end

% 验证核心函数
fprintf('\n验证核心函数...\n');
funcs = {'plate_locate', 'char_segment', 'char_recognize', ...
         'create_templates_from_real', 'compat'};
for i = 1:length(funcs)
    if exist(funcs{i}, 'file')
        fprintf('[✓] %s.m\n', funcs{i});
    else
        fprintf('[✗] %s.m 缺失！\n', funcs{i});
    end
end

% 生成模板（如果尚未生成）
fprintf('\n生成模板库...\n');
tp = fullfile(pwd, 'templates');
if ~exist(tp, 'dir'), mkdir(tp); end

try
    create_templates_from_real(real_tmpl, tp);
    pngs = dir(fullfile(tp, '*.png'));
    fprintf('[✓] 模板生成成功: %d个PNG\n', length(pngs));

    if exist(fullfile(tp, 'template_index.mat'), 'file')
        info = load(fullfile(tp, 'template_index.mat'));
        fprintf('[✓] 模板索引已保存 (type=%s)\n', info.template_index.type);
    end
catch err
    fprintf('[✗] 模板生成失败: %s\n', err.message);
end

% 快速合成测试
fprintf('\n快速合成测试...\n');
test_chars = {'鲁', 'B', '3', '2', '5', 'D', 'E'};

try
    % 生成测试图像
    gen_realistic_test('_verify_temp.jpg', '鲁B325DE');
    img = imread('_verify_temp.jpg');

    % 定位
    [plate_img, plate_rect] = plate_locate(img, 'color', 0.15);
    fprintf('  定位: [%d %d %d %d]\n', plate_rect(1), plate_rect(2), ...
        plate_rect(3), plate_rect(4));

    % 分割
    [~, char_imgs, ~] = char_segment(plate_img);
    fprintf('  分割: %d个字符\n', length(char_imgs));

    % 识别
    if length(char_imgs) >= 7
        opts = struct('use_demo_mode', false, ...
                      'use_real_samples', length(char_imgs) >= 7, ...
                      'verbose', false);
        [plate_str, ~, confs] = char_recognize(char_imgs, tp, opts);

        correct = sum(plate_str == '鲁B325DE');
        acc = correct / 7 * 100;
        fprintf('  识别: %s (期望: 鲁B325DE)\n', plate_str);
        fprintf('  正确: %d/7 (%.0f%%), 平均置信度: %.0f%%\n', ...
            correct, acc, mean(confs)*100);
    end

    % 清理
    delete('_verify_temp.jpg');

catch err
    fprintf('[✗] 合成测试失败: %s\n', err.message);
end

fprintf('\n========================================\n');
fprintf('  验证完成！\n');
fprintf('========================================\n');
fprintf('\n运行以下命令进行完整测试:\n');
fprintf('  >> test_teacher_photo\n');
fprintf('  >> debug_char(''teacher_photo.jpg'')\n');
fprintf('  >> test_recognition\n');
end
