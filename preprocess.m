function img_out = preprocess(img_in, operation)
% preprocess - 图像预处理模块
%   img_out = preprocess(img_in, operation)
%
%   支持的操作(operation)：
%     'gray'      - 灰度化
%     'binary'    - 二值化（Otsu方法）
%     'denoise'   - 中值滤波去噪
%     'enhance'   - 直方图均衡化增强
%     'edge'      - 边缘检测（Canny）
%     'morph'     - 形态学处理（闭运算）
%     'morph_open'- 形态学开运算
%     'sharpen'   - 锐化
%     'plate'     - 车牌图像综合预处理（用于定位前）
%     'char'      - 字符图像综合预处理（用于分割前）

if nargin < 2
    operation = 'plate';
end

switch lower(operation)
    case 'gray'
        % 灰度化
        if size(img_in, 3) == 3
            img_out = compat('rgb2gray', img_in);
        else
            img_out = img_in;
        end

    case 'binary'
        % 二值化 - Otsu自动阈值
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        level = compat('graythresh', img_gray);
        img_out = compat('im2bw', img_gray, level);

    case 'denoise'
        % 中值滤波去噪
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        img_out = compat('medfilt2', img_gray, [3 3]);

    case 'enhance'
        % 直方图均衡化增强对比度
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        img_out = compat('histeq', img_gray);

    case 'edge'
        % Canny边缘检测
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        img_out = compat('edge', img_gray, 'canny');

    case 'morph'
        % 形态学闭运算（先膨胀后腐蚀）
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        if ~islogical(img_gray)
            img_gray = compat('im2bw', img_gray);
        end
        se = compat('strel', 'rectangle', [5, 5]);
        img_out = compat('imclose', img_gray, se);

    case 'morph_open'
        % 形态学开运算（先腐蚀后膨胀）
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        if ~islogical(img_gray)
            img_gray = compat('im2bw', img_gray);
        end
        se = compat('strel', 'rectangle', [3, 3]);
        img_out = compat('imopen', img_gray, se);

    case 'sharpen'
        % 拉普拉斯锐化
        if size(img_in, 3) == 3
            img_gray = compat('rgb2gray', img_in);
        else
            img_gray = img_in;
        end
        h = compat('fspecial', 'laplacian', 0.2);
        img_out = compat('imfilter', img_gray, h);

    case 'plate'
        % 车牌定位前综合预处理
        img_out = preprocess_plate(img_in);

    case 'char'
        % 字符分割前综合预处理
        img_out = preprocess_char(img_in);

    otherwise
        error('未知的预处理操作：%s', operation);
end
end

function img_out = preprocess_plate(img_in)
% preprocess_plate - 车牌定位前的综合预处理
%   包括灰度化、增强、去噪

% 灰度化
if size(img_in, 3) == 3
    img_gray = compat('rgb2gray', img_in);
else
    img_gray = img_in;
end

% 中值滤波去噪
img_denoised = compat('medfilt2', img_gray, [3 3]);

% 直方图均衡化增强
img_out = compat('histeq', img_denoised);
end

function img_out = preprocess_char(img_in)
% preprocess_char - 字符分割/识别前的综合预处理
%   对车牌区域进行二值化、去噪、归一化

% 灰度化
if size(img_in, 3) == 3
    img_gray = compat('rgb2gray', img_in);
else
    img_gray = img_in;
end

% 增强对比度
img_enhanced = compat('histeq', img_gray);

% 中值滤波去噪
img_denoised = compat('medfilt2', img_enhanced, [3 3]);

% Otsu二值化
level = compat('graythresh', img_denoised);
img_bw = compat('im2bw', img_denoised, level);

% 确保字符为白色（1）背景为黑色（0）
% 对于蓝底白字车牌，二值化后字符应为白色
if mean(img_bw(:)) > 0.5
    img_bw = ~img_bw;
end

% 形态学处理：去除小噪点
img_out = compat('bwareaopen', img_bw, 30);
end
