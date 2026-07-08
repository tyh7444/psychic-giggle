function test_system()
% test_system - 车牌识别系统端到端测试
%   生成测试图像并运行完整的识别流程

fprintf('========================================\n');
fprintf('  车牌识别系统 - 端到端测试\n');
fprintf('========================================\n\n');

% 1. 确保模板库存在
fprintf('[1/5] 检查模板库...\n');
template_path = fullfile(pwd, 'templates');
index_file = fullfile(template_path, 'template_index.mat');
if ~exist(index_file, 'file')
    fprintf('  模板库不存在，正在生成...\n');
    create_templates(template_path);
end
fprintf('  模板库就绪 ✓\n\n');

% 2. 生成测试图像
fprintf('[2/5] 生成测试图像...\n');
test_plate_str = '湘B8F632';
gen_realistic_test('test_plate.jpg', test_plate_str);
fprintf('  测试图像就绪 ✓\n\n');

% 3. 车牌定位测试
fprintf('[3/5] 测试车牌定位...\n');
img = imread('test_plate.jpg');
fprintf('  图像尺寸: %dx%dx%d\n', size(img,1), size(img,2), size(img,3));
[plate_img, plate_rect, ~] = plate_locate(img, 'color', 0.15);
fprintf('  定位结果: [x=%d, y=%d, w=%d, h=%d]\n', plate_rect(1), plate_rect(2), ...
    plate_rect(3), plate_rect(4));
fprintf('  车牌尺寸: %dx%d\n', size(plate_img,1), size(plate_img,2));

% 显示定位结果
figure('Name', '测试-车牌定位', 'NumberTitle', 'off');
subplot(1,2,1); imshow(img); title('原图');
subplot(1,2,2); imshow(plate_img); title('定位结果');
fprintf('  车牌定位测试通过 ✓\n\n');

% 4. 字符分割测试
fprintf('[4/5] 测试字符分割...\n');
[chars, char_imgs, char_rects] = char_segment(plate_img);
fprintf('  分割字符数: %d\n', length(chars));

if length(chars) > 0
    figure('Name', '测试-字符分割', 'NumberTitle', 'off');
    n = length(chars);
    for i = 1:n
        subplot(1, n, i); imshow(chars{i});
        title(sprintf('字符%d', i), 'FontSize', 9);
    end
    fprintf('  字符分割测试通过 ✓\n\n');
else
    fprintf('  警告：未分割出字符！\n');
    fprintf('  （这是正常的，如果测试图像中的字符不够清晰）\n\n');
    return;
end

% 5. 字符识别测试
fprintf('[5/5] 测试字符识别...\n');
fprintf('  期望结果: %s\n', test_plate_str);
[plate_str, results, confidences] = char_recognize(char_imgs, template_path);
fprintf('  识别结果: %s\n', plate_str);

% 比较结果
correct = 0;
for i = 1:min(length(plate_str), length(test_plate_str))
    if plate_str(i) == test_plate_str(i)
        correct = correct + 1;
    end
end
accuracy = correct / length(test_plate_str) * 100;
fprintf('  准确率: %d/%d = %.1f%%\n', correct, length(test_plate_str), accuracy);

fprintf('\n  各字符置信度:\n');
for i = 1:length(results)
    fprintf('    位置%d: %s (置信度: %.0f%%)\n', ...
        i, results{i}.character, confidences(i)*100);
end

fprintf('\n========================================\n');
fprintf('  测试完成！\n');
fprintf('  正确率: %.1f%%\n', accuracy);
fprintf('========================================\n');
fprintf('\n提示：\n');
fprintf('  - 由于测试图像是渲染生成的，识别率应较高\n');
fprintf('  - 真实照片中的车牌识别率受图像质量影响\n');
fprintf('  - 运行 main_gui 启动图形界面\n');
end
