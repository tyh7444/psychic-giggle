function gen_test_image(filename, plate_str, bg_color)
% gen_test_image - 生成测试用的车辆图像（带模拟车牌）
%   gen_test_image(filename, plate_str, bg_color)
%
%   当没有真实车辆照片时，可用此函数生成测试图像
%   生成一张模拟的蓝色车牌图像用于测试系统流程
%
%   输入：
%     filename - 保存的文件名（可选，默认'test_car.jpg'）
%     plate_str- 车牌字符串（可选，默认'京A12345'）
%     bg_color - 背景颜色（可选，默认随机选择）
%
%   示例：
%     gen_test_image();
%     gen_test_image('my_car.jpg', '湘B8F632');
%     gen_test_image('car1.jpg', '粤C2H79K');

if nargin < 1 || isempty(filename)
    filename = 'test_car.jpg';
end
if nargin < 2 || isempty(plate_str)
    % 随机生成一个测试车牌号
    provinces = {'京','津','沪','渝','冀','豫','云','辽','湘','粤','苏','浙','鄂','川'};
    letters = setdiff('A':'Z', ['I', 'O']);
    plate_str = [provinces{randi(length(provinces))}, ...
                 letters(randi(length(letters))), ...
                 letters(randi(length(letters))), ...
                 num2str(randi(9)), num2str(randi(9)), num2str(randi(9)), num2str(randi(9))];
end
if nargin < 3 || isempty(bg_color)
    bg_colors = {'red', 'green', 'gray', 'white', 'silver', 'black'};
    bg_color = bg_colors{randi(length(bg_colors))};
end

% ===== 创建场景图像 =====
img_width = 800;
img_height = 500;

% 背景色映射
switch lower(bg_color)
    case 'red'
        bg_rgb = [180, 40, 40];
    case 'green'
        bg_rgb = [40, 140, 60];
    case 'gray'
        bg_rgb = [150, 150, 150];
    case 'white'
        bg_rgb = [240, 240, 240];
    case 'silver'
        bg_rgb = [200, 200, 210];
    case 'black'
        bg_rgb = [40, 40, 40];
    otherwise
        bg_rgb = [120, 130, 140];
end

% 创建背景
img = uint8(ones(img_height, img_width, 3) * 255);

% 绘制车身（简化表示）
car_top = round(img_height * 0.15);
car_bottom = round(img_height * 0.75);
car_left = round(img_width * 0.05);
car_right = round(img_width * 0.95);

% 车身渐变颜色
for y = 1:img_height
    for x = 1:img_width
        if y >= car_top && y <= car_bottom && x >= car_left && x <= car_right
            % 添加一些纹理变化
            noise = randi([-15, 15]);
            for c = 1:3
                val = bg_rgb(c) + noise;
                img(y, x, c) = uint8(max(0, min(255, val)));
            end
        end
    end
end

% 添加一些细节（车窗等）
window_top = car_top + round((car_bottom - car_top) * 0.05);
window_bottom = car_top + round((car_bottom - car_top) * 0.4);
window_left = car_left + round((car_right - car_left) * 0.1);
window_right = car_right - round((car_right - car_left) * 0.1);

for y = window_top:window_bottom
    for x = window_left:window_right
        img(y, x, :) = uint8([60, 80, 100] + randi([-5, 5]));
    end
end

% ===== 生成车牌 =====
plate_w = 200;
plate_h = 50;
plate_x = round(img_width / 2 - plate_w / 2);
plate_y = car_bottom - plate_h - round((car_bottom - car_top) * 0.1);

% 蓝色车牌背景
for y = 0:plate_h-1
    for x = 0:plate_w-1
        px = plate_x + x;
        py = plate_y + y;
        if px >= 1 && px <= img_width && py >= 1 && py <= img_height
            % 车牌蓝底：B值较高
            b_val = 180 + randi([-10, 20]);
            r_val = 30 + randi([-5, 10]);
            g_val = 50 + randi([-5, 15]);
            img(py, px, 1) = uint8(max(0, min(255, r_val)));
            img(py, px, 2) = uint8(max(0, min(255, g_val)));
            img(py, px, 3) = uint8(max(0, min(255, b_val)));
        end
    end
end

% 在车牌上绘制白色字符
char_count = length(plate_str);
char_spacing = plate_w / (char_count + 1);

for i = 1:char_count
    cx = plate_x + round(char_spacing * (i - 0.2));
    cy = plate_y + round(plate_h / 2 + 8);

    % 用白色像素绘制字符（简化：画白色矩形块模拟字符）
    char_h = round(plate_h * 0.55);
    char_w = round(char_spacing * 0.5);

    % 确定字符宽度（字母和数字不同）
    ch = plate_str(i);
    if ch >= '0' && ch <= '9'
        cw = round(char_w * 0.7);
    elseif (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')
        cw = round(char_w * 0.8);
    else
        cw = char_w;  % 汉字
    end

    for dy = -round(char_h/2):round(char_h/2)
        for dx = -round(cw/2):round(cw/2)
            px = cx + dx;
            py = cy + dy;
            if px > 1 && px <= img_width && py > 1 && py <= img_height
                img(py, px, :) = uint8([250, 250, 250]);
            end
        end
    end
end

% 保存图像
imwrite(img, filename);
fprintf('测试图像已生成：%s (车牌: %s)\n', filename, plate_str);
fprintf('图像尺寸：%d x %d\n', img_width, img_height);
fprintf('车牌位置：[x=%d, y=%d, w=%d, h=%d]\n', plate_x, plate_y, plate_w, plate_h);
fprintf('\n提示：此图片用于测试车牌识别系统流程\n');
end
