function [corrected_img, angle] = plate_straighten(plate_img)
% plate_straighten - 车牌倾斜校正 (向量化版，快速)
%   纯MATLAB核心运算，不依赖工具箱

[h, w, nch] = size(plate_img);
angle = 0;

% ===== 通过蓝色像素协方差获取倾斜角度 =====
if nch == 3
    R = double(plate_img(:,:,1));
    G = double(plate_img(:,:,2));
    B = double(plate_img(:,:,3));
    mask = (B > (R + G)) & (B > 50) & (B < 180);
    [rows, cols] = find(mask);
    if length(rows) > 100
        mr = mean(rows); mc = mean(cols);
        cr = rows - mr; cc = cols - mc;
        a = sum(cr.*cr); b = sum(cr.*cc); d = sum(cc.*cc);
        if (a - d) ~= 0
            angle = 0.5 * atan2(2*b, a-d) * 180 / pi;
        end
    end
end

if abs(angle) > 45, angle = angle - 90*sign(angle); end
if abs(angle) < 1.5, corrected_img = plate_img; return; end

% ===== 向量化旋转 =====
rad = -angle * pi / 180;
cos_a = cos(rad); sin_a = sin(rad);

cx = (w+1)/2; cy = (h+1)/2;
cn = [1-cx 1-cy; w-cx 1-cy; w-cx h-cy; 1-cx h-cy];
nc = [cn(:,1)*cos_a - cn(:,2)*sin_a, cn(:,1)*sin_a + cn(:,2)*cos_a];
new_w = ceil(max(nc(:,1)) - min(nc(:,1))) + 2;
new_h = ceil(max(nc(:,2)) - min(nc(:,2))) + 2;
new_cx = (new_w+1)/2; new_cy = (new_h+1)/2;

% 生成源坐标映射 (标准meshgrid: X水平, Y垂直)
[X, Y] = meshgrid(1:new_w, 1:new_h);
SX = (X - new_cx)*cos_a + (Y - new_cy)*sin_a + cx;
SY = -(X - new_cx)*sin_a + (Y - new_cy)*cos_a + cy;

% 双线性插值
x0 = floor(SX); y0 = floor(SY);
x1 = x0 + 1; y1 = y0 + 1;
dx = SX - x0; dy = SY - y0;

valid = (x0 >= 1) & (x1 <= w) & (y0 >= 1) & (y1 <= h);

corrected_img = zeros(new_h, new_w, nch, 'uint8');
for ch = 1:nch
    ch_data = double(plate_img(:,:,ch));
    ch_out = zeros(new_h, new_w);

    % 四个角点
    idx00 = sub2ind([h,w], y0(valid), x0(valid));
    idx01 = sub2ind([h,w], y1(valid), x0(valid));
    idx10 = sub2ind([h,w], y0(valid), x1(valid));
    idx11 = sub2ind([h,w], y1(valid), x1(valid));

    ch_out(valid) = ch_data(idx00).*(1-dx(valid)).*(1-dy(valid)) + ...
                    ch_data(idx10).*dx(valid).*(1-dy(valid)) + ...
                    ch_data(idx01).*(1-dx(valid)).*dy(valid) + ...
                    ch_data(idx11).*dx(valid).*dy(valid);

    corrected_img(:,:,ch) = uint8(ch_out);
end

% ===== 裁剪黑边 =====
if nch == 3
    gc = 0.2989*double(corrected_img(:,:,1)) + ...
         0.5870*double(corrected_img(:,:,2)) + ...
         0.1140*double(corrected_img(:,:,3));
else
    gc = double(corrected_img);
end
rm = mean(gc, 2); cm = mean(gc, 1);
th = max(max(rm), max(cm)) * 0.03;
vr = find(rm > th); vc = find(cm > th);
if ~isempty(vr) && ~isempty(vc) && length(vr) > 5 && length(vc) > 10
    r1 = max(1, vr(1)-2); r2 = min(new_h, vr(end)+2);
    c1 = max(1, vc(1)-2); c2 = min(new_w, vc(end)+2);
    corrected_img = corrected_img(r1:r2, c1:c2, :);
end
end
