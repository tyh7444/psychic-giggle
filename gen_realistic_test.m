function gen_realistic_test(filename, plate_str)
% gen_realistic_test - 生成带真实字符的模拟车牌测试图像
%   使用与模板相同的方法渲染字符到车牌上
%
%   示例：
%     gen_realistic_test('test_plate.jpg', '京A12345');
%     gen_realistic_test('plate1.jpg', '湘B8F632');

if nargin < 1 || isempty(filename)
    filename = 'test_plate.jpg';
end
if nargin < 2 || isempty(plate_str)
    provinces = {'京','津','沪','渝','冀','豫','云','辽','湘','粤','苏','浙','鄂','川'};
    letters_chars = setdiff('A':'Z', ['I', 'O']);
    plate_str = [provinces{randi(length(provinces))}, ...
                 letters_chars(randi(length(letters_chars))), ...
                 letters_chars(randi(length(letters_chars))), ...
                 num2str(randi(9)), num2str(randi(9)), ...
                 num2str(randi(9)), num2str(randi(9))];
end

% 车牌尺寸
plate_w = 440;
plate_h = 140;
margin = 4;

% 创建蓝色车牌背景
plate_img = uint8(zeros(plate_h, plate_w, 3));
for y = 1:plate_h
    for x = 1:plate_w
        % 边缘白色边框
        if x <= margin || x > plate_w-margin || y <= margin || y > plate_h-margin
            plate_img(y, x, :) = uint8([240, 240, 240]);
        else
            % 蓝色底
            plate_img(y, x, 1) = uint8(20 + randi([-5, 8]));
            plate_img(y, x, 2) = uint8(45 + randi([-8, 12]));
            plate_img(y, x, 3) = uint8(175 + randi([-10, 15]));
        end
    end
end

% 使用figure渲染字符到车牌（1×尺寸，与create_templates的渲染参数一致）
fig = figure('Visible', 'off', 'Position', [100, 100, plate_w, plate_h]);

% 先显示车牌
imshow(plate_img);
hold on;

n_chars = length(plate_str);
char_spacing = (plate_w - 2*margin) / (n_chars + 1);

for i = 1:n_chars
    cx = margin + char_spacing * i;
    cy = plate_h / 2 + 2;

    text(cx, cy, plate_str(i), ...
        'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'middle', ...
        'FontSize', plate_h * 0.5, ...
        'FontWeight', 'bold', ...
        'FontName', 'SimHei', ...
        'Color', 'white');
end

% 添加分隔符圆点
if n_chars >= 2
    dot_x = margin + char_spacing * 2.6;
    dot_y = plate_h / 2 + 5;
    plot(dot_x, dot_y, 'w.', 'MarkerSize', 12);
end

hold off;

% 捕获图像
frame = getframe(gca);
result = frame.cdata;
close(fig);

% 裁剪到车牌大小
result = result(1:plate_h, 1:plate_w, :);

% 保存
imwrite(result, filename);
fprintf('测试车牌已生成：%s (车牌号: %s)\n', filename, plate_str);
fprintf('尺寸：%d x %d\n', plate_w, plate_h);
end
