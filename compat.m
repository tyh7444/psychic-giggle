function varargout = compat(func_name, varargin)
% compat - Image Processing Toolbox兼容层
%   当IPT不可用时提供替代实现
%   用法：compat('函数名', 参数...)
%
% 支持的函数：
%   rgb2gray, im2bw, imbinarize, graythresh, histeq
%   medfilt2, imresize, bwareaopen, bwconncomp
%   strel, imdilate, imerode, imclose, imopen
%   imfill, edge, regionprops, imnoise
%   imtophat, imfilter, fspecial

switch lower(func_name)
    case 'rgb2gray'
        varargout{1} = compat_rgb2gray(varargin{:});
    case {'im2bw', 'imbinarize'}
        varargout{1} = compat_im2bw(varargin{:});
    case 'graythresh'
        varargout{1} = compat_graythresh(varargin{:});
    case 'histeq'
        varargout{1} = compat_histeq(varargin{:});
    case 'medfilt2'
        varargout{1} = compat_medfilt2(varargin{:});
    case 'imresize'
        varargout{1} = compat_imresize(varargin{:});
    case 'bwareaopen'
        varargout{1} = compat_bwareaopen(varargin{:});
    case 'bwconncomp'
        varargout{1} = compat_bwconncomp(varargin{:});
    case 'strel'
        varargout{1} = compat_strel(varargin{:});
    case 'imdilate'
        varargout{1} = compat_imdilate(varargin{:});
    case 'imerode'
        varargout{1} = compat_imerode(varargin{:});
    case 'imclose'
        varargout{1} = compat_imclose(varargin{:});
    case 'imopen'
        varargout{1} = compat_imopen(varargin{:});
    case 'imfill'
        varargout{1} = compat_imfill(varargin{:});
    case 'edge'
        varargout{1} = compat_edge(varargin{:});
    case 'regionprops'
        varargout{1} = compat_regionprops(varargin{:});
    case 'imnoise'
        varargout{1} = compat_imnoise(varargin{:});
    case 'imtophat'
        varargout{1} = compat_imtophat(varargin{:});
    case 'imfilter'
        varargout{1} = compat_imfilter(varargin{:});
    case 'fspecial'
        varargout{1} = compat_fspecial(varargin{:});
    otherwise
        error('compat: 不支持的函数 "%s"', func_name);
end
end

% ===== 颜色空间转换 =====
function gray = compat_rgb2gray(img)
if size(img, 3) == 1
    gray = img;
else
    gray = 0.2989 * double(img(:,:,1)) + ...
           0.5870 * double(img(:,:,2)) + ...
           0.1140 * double(img(:,:,3));
    gray = uint8(gray);
end
end

% ===== 二值化 =====
function bw = compat_im2bw(img, level)
if nargin < 2
    level = 0.5;
end
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
bw = double(img) > (level * 255);
end

% ===== Otsu阈值 =====
function level = compat_graythresh(img)
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
img = double(img);
img = img(:);

% Otsu算法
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

% ===== 直方图均衡化 =====
function out = compat_histeq(img)
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
img = double(img);
[h, w] = size(img);

% 计算直方图
hist_vals = histcounts(img(:), 0:256);
cdf = cumsum(hist_vals) / (h * w);

% 映射
out = uint8(round(cdf(max(1, round(img) + 1)) * 255));
out = reshape(out, [h, w]);
end

% ===== 中值滤波 =====
function out = compat_medfilt2(img, ksize)
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
img = double(img);
[h, w] = size(img);
kh = ksize(1);
kw = ksize(2);
pad_h = floor(kh/2);
pad_w = floor(kw/2);

padded = padarray_compat(img, [pad_h, pad_w], 'replicate', 'both');
out = zeros(h, w);

for i = 1:h
    for j = 1:w
        window = padded(i:i+kh-1, j:j+kw-1);
        out(i, j) = median(window(:));
    end
end
out = uint8(out);
end

% ===== 图像缩放 =====
function out = compat_imresize(img, target_size)
if size(img, 3) == 3
    % 彩色图像逐通道处理
    out = zeros([target_size(1), target_size(2), 3]);
    for c = 1:3
        out(:,:,c) = resize_2d(double(img(:,:,c)), target_size);
    end
    out = uint8(out);
else
    out = resize_2d(double(img), target_size);
    if islogical(img)
        out = out > 0.5;
    else
        out = uint8(out);
    end
end
end

function out = resize_2d(img, target_size)
[h, w] = size(img);
new_h = target_size(1);
new_w = target_size(2);

% 双线性插值
[x_old, y_old] = meshgrid(...
    linspace(1, w, new_w), ...
    linspace(1, h, new_h));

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

% ===== 去除小面积区域 =====
function out = compat_bwareaopen(bw, min_area)
CC = compat_bwconncomp(bw);
out = false(size(bw));

for i = 1:CC.NumObjects
    if length(CC.PixelIdxList{i}) >= min_area
        out(CC.PixelIdxList{i}) = true;
    end
end
end

% ===== 连通组件 =====
function CC = compat_bwconncomp(bw)
[h, w] = size(bw);
labels = zeros(h, w);
current_label = 0;
equiv = [];

% 第一遍扫描
for y = 1:h
    for x = 1:w
        if ~bw(y, x), continue; end

        % 检查邻居
        neighbors = [];
        if x > 1 && labels(y, x-1) > 0
            neighbors(end+1) = labels(y, x-1);
        end
        if y > 1 && labels(y-1, x) > 0
            neighbors(end+1) = labels(y-1, x);
        end
        if y > 1 && x > 1 && labels(y-1, x-1) > 0
            neighbors(end+1) = labels(y-1, x-1);
        end
        if y > 1 && x < w && labels(y-1, x+1) > 0
            neighbors(end+1) = labels(y-1, x+1);
        end

        if isempty(neighbors)
            current_label = current_label + 1;
            labels(y, x) = current_label;
        else
            min_label = min(neighbors);
            labels(y, x) = min_label;

            % 更新等价表
            for n = neighbors
                if n ~= min_label
                    equiv(end+1, :) = [n, min_label];  %#ok<AGROW>
                end
            end
        end
    end
end

% 解析等价关系
if ~isempty(equiv)
    for i = 1:size(equiv, 1)
        labels(labels == equiv(i,1)) = equiv(i,2);
    end
end

% 重新编号
unique_labels = unique(labels(labels > 0));
num_objects = length(unique_labels);
PixelIdxList = cell(1, num_objects);
for i = 1:num_objects
    PixelIdxList{i} = find(labels == unique_labels(i));
end

CC = struct('Connectivity', 8, 'ImageSize', [h, w], ...
    'NumObjects', num_objects, 'PixelIdxList', PixelIdxList);
end

% ===== 结构元素 =====
function se = compat_strel(shape, param)
if strcmp(shape, 'rectangle')
    se = ones(param(1), param(2));
elseif strcmp(shape, 'disk')
    r = param;
    [x, y] = meshgrid(-r:r, -r:r);
    se = double(x.^2 + y.^2 <= r^2);
elseif strcmp(shape, 'line')
    len = param(1);
    angle = param(2);
    se = zeros(ceil(len), ceil(len));
    if angle == 0
        se(ceil(len/2), 1:min(len, size(se,2))) = 1;
    elseif angle == 90
        se(1:min(len, size(se,1)), ceil(len/2)) = 1;
    else
        se(ceil(len/2), ceil(len/2)) = 1;
    end
else
    se = ones(3, 3);
end
end

% ===== 形态学膨胀（向量化加速版） =====
function out = compat_imdilate(bw, se)
% 使用卷积加速：dilate(bw,se) = conv2(bw,se,'same') > 0
out = conv2(double(bw), double(se), 'same') > 0;
end

% ===== 形态学腐蚀（向量化加速版） =====
function out = compat_imerode(bw, se)
% 使用卷积加速：erode(bw,se) = conv2(bw,se,'same') == sum(se(:))
nz = sum(se(:) > 0);
out = conv2(double(bw), double(se), 'same') >= nz;
end

% ===== 形态学闭运算 =====
function out = compat_imclose(bw, se)
out = compat_imerode(compat_imdilate(bw, se), se);
end

% ===== 形态学开运算 =====
function out = compat_imopen(bw, se)
out = compat_imdilate(compat_imerode(bw, se), se);
end

% ===== 填充空洞 =====
function out = compat_imfill(bw, ~)
out = ~compat_bwareaopen(~bw, 1);
% 简化实现：反转后填充背景
[h, w] = size(bw);

% 从边缘开始填充背景
filled_bg = false(h, w);
stack = [];

% 添加所有边缘白色像素
for x = 1:w
    if ~bw(1, x), stack = [stack; 1, x]; end
    if ~bw(h, x), stack = [stack; h, x]; end
end
for y = 1:h
    if ~bw(y, 1), stack = [stack; y, 1]; end
    if ~bw(y, w), stack = [stack; y, w]; end
end

while ~isempty(stack)
    pos = stack(1, :);
    stack(1, :) = [];
    y = pos(1); x = pos(2);

    if y < 1 || y > h || x < 1 || x > w, continue; end
    if bw(y, x) || filled_bg(y, x), continue; end

    filled_bg(y, x) = true;

    stack = [stack; y-1, x; y+1, x; y, x-1; y, x+1];  %#ok<AGROW>
end

out = ~filled_bg;
end

% ===== 边缘检测 =====
function out = compat_edge(img, method, ~, ~)
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
img = double(img);

% Sobel算子
Gx = [-1 0 1; -2 0 2; -1 0 1];
Gy = [-1 -2 -1; 0 0 0; 1 2 1];

grad_x = conv2(img, Gx, 'same');
grad_y = conv2(img, Gy, 'same');
mag = sqrt(grad_x.^2 + grad_y.^2);

% 自动阈值
thresh = 0.1 * max(mag(:));
out = mag > thresh;
end

% ===== 区域属性 =====
function stats = compat_regionprops(bw, varargin)
% 接受二值图像或bwconncomp结构体
if isstruct(bw) && isfield(bw, 'PixelIdxList')
    % 已经是CC结构体
    CC = bw;
    isCC = true;
else
    CC = compat_bwconncomp(bw);
    isCC = false;
end
stats = struct([]);

for i = 1:CC.NumObjects
    pixels = CC.PixelIdxList{i};
    [rows, cols] = ind2sub(CC.ImageSize, pixels);

    bb_x = min(cols);
    bb_y = min(rows);
    bb_w = max(cols) - bb_x + 1;
    bb_h = max(rows) - bb_y + 1;

    stats(i).Area = length(pixels);
    stats(i).BoundingBox = [bb_x, bb_y, bb_w, bb_h];
    stats(i).PixelIdxList = pixels;
end
end

% ===== 噪声叠加 =====
function out = compat_imnoise(img, type, varargin)
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
img = double(img);
[h, w] = size(img);

switch lower(type)
    case 'gaussian'
        m = varargin{1};
        v = varargin{2};
        noise = m + sqrt(v) * randn(h, w);
        out = uint8(max(0, min(255, img + noise * 255)));

    case 'salt & pepper'
        d = varargin{1};
        out = img;
        mask = rand(h, w) < d;
        salt_pepper = rand(h, w) < 0.5;
        out(mask & salt_pepper) = 255;
        out(mask & ~salt_pepper) = 0;
        out = uint8(out);

    case 'speckle'
        v = varargin{1};
        noise = sqrt(v) * randn(h, w);
        out = uint8(max(0, min(255, img + img .* noise)));

    otherwise
        out = uint8(img);
end
end

% ===== 顶帽变换 =====
function out = compat_imtophat(img, se)
% imtophat: 原图减去开运算结果
opened = compat_imopen(compat_im2bw(img), se);
out = double(compat_im2bw(img)) - double(opened);
out = uint8(max(0, min(255, out * 255)));
end

% ===== 图像滤波 =====
function out = compat_imfilter(img, h)
if size(img, 3) == 3
    img = compat_rgb2gray(img);
end
img = double(img);
out = conv2(img, double(h), 'same');
out = uint8(max(0, min(255, out)));
end

% ===== 特殊滤波器 =====
function h = compat_fspecial(type, varargin)
switch lower(type)
    case 'laplacian'
        alpha = varargin{1};
        h = alpha * [0 1 0; 1 -4 1; 0 1 0];
    case 'gaussian'
        h = fspecial_gauss(varargin{:});
    case 'average'
        s = varargin{1};
        h = ones(s) / (s * s);
    case 'disk'
        r = varargin{1};
        [x, y] = meshgrid(-r:r, -r:r);
        h = double(x.^2 + y.^2 <= r^2);
        h = h / sum(h(:));
    case 'sobel'
        h = [-1 0 1; -2 0 2; -1 0 1];
    otherwise
        h = ones(3) / 9;
end
end

function h = fspecial_gauss(hsize, sigma)
if nargin < 2, sigma = 0.5; end
if numel(hsize) == 1, hsize = [hsize hsize]; end
siz = (hsize-1)/2;
[x, y] = meshgrid(-siz(2):siz(2), -siz(1):siz(1));
h = exp(-(x.*x + y.*y) / (2*sigma*sigma));
h = h / sum(h(:));
end


% ===== 数组填充（替代padarray） =====
function out = padarray_compat(img, padsize, padval, direction)
if nargin < 3, padval = 0; end
if nargin < 4, direction = 'both'; end

[h, w] = size(img);
ph = padsize(1);
pw = padsize(2);

if strcmp(padval, 'replicate')
    % Replicate padding
    out = zeros(h + 2*ph, w + 2*pw);
    out(ph+1:ph+h, pw+1:pw+w) = img;
    % Fill edges
    for i = 1:ph
        out(i, pw+1:pw+w) = img(1, :);           % top
        out(h+ph+i, pw+1:pw+w) = img(h, :);      % bottom
    end
    for j = 1:pw
        out(:, j) = out(:, pw+1);                  % left
        out(:, w+pw+j) = out(:, w+pw);             % right
    end
else
    out = repmat(double(padval), h + 2*ph, w + 2*pw);
    out(ph+1:ph+h, pw+1:pw+w) = double(img);
end
end
