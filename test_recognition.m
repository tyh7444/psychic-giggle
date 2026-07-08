function test_recognition()
% test_recognition - 字符识别算法专项测试 (v5.0)
%   测试改进版在易混淆字符对上的表现
%   使用真实字符模板(4020)进行多样本匹配

fprintf('========================================\n');
fprintf('  字符识别算法验证测试 (v5.0)\n');
fprintf('========================================\n\n');

% 1. 确保模板库存在
template_path = fullfile(pwd, 'templates');
index_file = fullfile(template_path, 'template_index.mat');
real_template_dir = fullfile(pwd, '字符模板(4020)');

if ~exist(index_file, 'file') || ...
   (exist(real_template_dir, 'dir') && ~strcmp(get_tmpl_type(index_file), 'real_bmp'))
    fprintf('[初始化] 从真实字符模板(4020)生成模板库...\n');
    if exist(real_template_dir, 'dir')
        create_templates_from_real(real_template_dir, template_path);
    else
        create_templates(template_path);
    end
end

% 2. 易混淆字符对测试
fprintf('\n=== 易混淆字符对测试 ===\n\n');

confusing_pairs = {
    % {车牌, 易混淆位}
    '湘B8F632',  [2 3];     % B vs 8
    '京A0D567',  [2 3];     % 0 vs D
    '鲁Q02345',  [1 2];     % Q vs 0
    '苏Z2A678',  [1 2];     % Z vs 2
    '粤S58901',  [1 2];     % S vs 5
    '浙CGH123',  [1 2 3];   % C vs G
    '豫671890',  [1 2 3];   % 6 vs 7 vs 1
    '川B0ODQ8',  [2 3 4 5]; % B vs 0 vs O vs D vs Q 终极混淆
    '蒙B8S5Z2',  [2 3 4 5]; % 多重混淆
};

total_chars = 0;
correct_chars = 0;

for test_idx = 1:length(confusing_pairs)
    plate_str = confusing_pairs{test_idx, 1};
    check_positions = confusing_pairs{test_idx, 2};

    fprintf('[测试%d] 车牌: %s (关注位置: %s)\n', ...
        test_idx, plate_str, mat2str(check_positions));

    % 生成测试图像
    gen_realistic_test(sprintf('_test_temp_%d.jpg', test_idx), plate_str);
    img = imread(sprintf('_test_temp_%d.jpg', test_idx));

    % 定位
    [plate_img, ~] = plate_locate(img, 'color', 0.15);

    % 分割
    [~, char_imgs, ~] = char_segment(plate_img);

    if length(char_imgs) < length(plate_str)
        fprintf('  ⚠ 分割得到 %d 个字符（期望 %d 个）\n', length(char_imgs), length(plate_str));
    end

    % 识别
    rec_options = struct('use_demo_mode', false, ...
                         'use_real_samples', true, ...
                         'verbose', false);
    [recognized, results, confidences] = char_recognize(char_imgs, template_path, rec_options);

    % 对比
    fprintf('  期望: %s\n', plate_str);
    fprintf('  识别: %s\n', recognized);

    correct = 0;
    for i = 1:min(length(plate_str), length(recognized))
        total_chars = total_chars + 1;
        if recognized(i) == plate_str(i)
            correct = correct + 1;
            correct_chars = correct_chars + 1;
            fprintf('    [%d] %s ✓ (conf=%.0f%%)\n', i, recognized(i), confidences(i)*100);
        else
            fprintf('    [%d] %s ✗ 期望%s (conf=%.0f%%)\n', i, recognized(i), plate_str(i), confidences(i)*100);
        end
    end

    % 清理
    delete(sprintf('_test_temp_%d.jpg', test_idx));
    fprintf('\n');
end

% 3. 总结
fprintf('========================================\n');
fprintf('  测试总结\n');
fprintf('  总字符数: %d\n', total_chars);
fprintf('  正确识别: %d\n', correct_chars);
fprintf('  准确率: %.1f%%\n', correct_chars / total_chars * 100);
fprintf('========================================\n');

% 易混淆对专项分析
fprintf('\n=== 易混淆对专项诊断 ===\n');
fprintf('  B vs 8: 孔洞数相同(都是2)，依赖NCC+结构特征区分\n');
fprintf('  0 vs D vs O: 孔洞数相同(都是1)，依赖NCC空间结构\n');
fprintf('  Q vs 0: Q右下角有笔画，NCC应能捕获\n');
fprintf('  Z vs 2: 笔画走向不同(尖锐vs圆润)\n');
fprintf('  S vs 5: S=1连续弧线, 5=2段笔画(顶部横+下部弧)\n');
fprintf('  C vs G: G有横笔画，欧拉数不同\n');
fprintf('  6 vs 9: 重心位置不同(6偏上,9偏下)\n');
fprintf('  7 vs 1: 7有顶横笔画\n');

% 若准确率不高，给出建议
acc = correct_chars / max(1, total_chars) * 100;
if acc < 90
    fprintf('\n⚠ 准确率偏低，建议检查:\n');
    fprintf('  1. 模板库质量 → 重新运行 create_templates_from_real\n');
    fprintf('  2. 分割质量 → 字符是否完整(有无截断)\n');
    fprintf('  3. 二值化 → 字符是否为白色前景\n');
    fprintf('  4. 归一化 → 字符是否居中对齐\n');
end
end

% ===== 辅助函数 =====
function t = get_tmpl_type(index_file)
try
    data = load(index_file);
    if isfield(data, 'template_index') && isfield(data.template_index, 'type')
        t = data.template_index.type;
    else
        t = 'unknown';
    end
catch
    t = 'unknown';
end
end
end
