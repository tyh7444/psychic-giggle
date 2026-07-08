% diag_real.m - 诊断真实车牌：逐个策略测试
addpath(pwd);
img = imread('real_plate.jpg');
expected = '鲁B325DE';

[pi, pr] = plate_locate(img, 'color', 0.15);
ph = size(pi,1); pw = size(pi,2);
fprintf('Plate: %dx%d\n\n', ph, pw);

% 预处理
pg = compat('rgb2gray', pi);
pe = compat('histeq', pg);
pd = compat('medfilt2', pe, [3 3]);

% 测试不同二值化策略
strategies = {
    'Otsu',      compat('im2bw', pd, compat('graythresh', pd));
    'Th=90',     double(pd) > 90;
    'Th=110',    double(pd) > 110;
    'Th=130',    double(pd) > 130;
    'Th=150',    double(pd) > 150;
};

for s = 1:size(strategies, 1)
    name = strategies{s, 1};
    bw = strategies{s, 2};

    % 确保白字黑底
    if mean(bw(:)) > 0.5, bw = ~bw; end
    bw = compat('bwareaopen', bw, 5);

    % 直接从segment_by_cc提取字符（复制其逻辑）
    CC = compat('bwconncomp', bw);
    stats = compat('regionprops', CC, 'BoundingBox', 'Area', 'PixelIdxList');

    [plate_h, plate_w] = size(bw);
    min_ch = plate_h * 0.10;
    max_ch = plate_h * 1.1;
    min_cw = plate_w * 0.008;
    max_cw = plate_w * 0.30;

    chars = {}; rects = [];
    for i = 1:CC.NumObjects
        bb = stats(i).BoundingBox;
        area = stats(i).Area;
        w = bb(3); h = bb(4);
        if h < min_ch || h > max_ch, continue; end
        if w < min_cw || w > max_cw, continue; end
        aspect = w / h;
        if aspect > 2.2 || aspect < 0.06, continue; end
        if area < 6, continue; end

        h_pad = max(2, round(bb(3)*0.08));
        x1 = max(1, floor(bb(1))-h_pad);
        x2 = min(plate_w, ceil(bb(1)+bb(3))+h_pad);

        [pix_rows, ~] = ind2sub([plate_h, plate_w], stats(i).PixelIdxList);
        char_top = min(pix_rows); char_bot = max(pix_rows);
        char_h = char_bot - char_top + 1;
        v_pad = max(2, round(char_h*0.08));
        y1 = max(1, char_top-v_pad);
        y2 = min(plate_h, char_bot+v_pad);

        char_img = bw(y1:y2, x1:x2);
        chars{end+1} = char_img;
        rects(end+1, :) = [x1, y1, x2-x1+1, y2-y1+1];
    end

    % 归一化
    n = length(chars);
    ci = cell(1, n);
    for i = 1:n
        ci{i} = compat('imresize', logical(chars{i}), [42, 24]);
        if ~islogical(ci{i}), ci{i} = ci{i} > 0.5; end
    end

    % 识别
    if n > 0
        [ps, rs] = char_recognize(ci);
        correct = 0;
        for i = 1:min(n, length(expected))
            if ps(i) == expected(i), correct = correct + 1; end
        end
        fprintf('%s: %d chars → %s (correct=%d/%d)\n', name, n, ps, correct, n);
        if n >= 3
            fprintf('  scores: ');
            for i = 1:n
                fprintf('%s=%.2f ', rs{i}.character, rs{i}.score);
            end
            fprintf('\n');
        end
    else
        fprintf('%s: 0 chars\n', name);
    end
end
