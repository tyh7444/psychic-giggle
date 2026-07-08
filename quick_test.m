% quick_test.m - 快速验证：直接用模板生成的字符测试char_recognize
addpath(pwd);
create_templates;
tp = fullfile(pwd, 'templates');

fprintf('\n=== 直接测试：pipe_matched_template 生成 → char_recognize 识别 ===\n');

% 为每个测试字符生成图像
test_chars = {'湘', 'B', '8', 'F', '6', '3', '2'};
n = length(test_chars);
all_imgs = cell(1, n);

for i = 1:n
    ch = test_chars{i};
    % 用与create_templates完全相同的管道生成字符
    img = gen_one_char(ch);
    all_imgs{i} = img;
    fprintf('  生成 %s: %dx%d white=%.1f%%\n', ch, size(img,1), size(img,2), mean(img(:))*100);
end

% 通过char_recognize识别
[plate_str, results, confidences] = char_recognize(all_imgs, tp);

correct = 0;
for i = 1:min(n, length(plate_str))
    if plate_str(i) == test_chars{i}
        correct = correct + 1;
        fprintf('  [%d] %s ✓\n', i, plate_str(i));
    else
        fprintf('  [%d] %s ✗ (expected %s)\n', i, plate_str(i), test_chars{i});
    end
end
fprintf('\nAccuracy: %d/%d = %.0f%%\n', correct, n, correct/n*100);

function img_out = gen_one_char(ch)
    % pipe_matched_template的独立副本
    render_h = 140; render_w = 80;
    font_size = round(render_h * 0.5);
    out_h = 42; out_w = 24;

    fig = figure('Visible', 'off', 'Position', [100 100 render_w*3 render_h*3]);
    bg = uint8(zeros(render_h, render_w, 3));
    for y = 1:render_h
        for x = 1:render_w
            bg(y, x, 1) = uint8(25 + randi([-5, 8]));
            bg(y, x, 2) = uint8(48 + randi([-8, 12]));
            bg(y, x, 3) = uint8(178 + randi([-10, 15]));
        end
    end
    imshow(bg); hold on;
    text(render_w/2, render_h/2 + 2, ch, ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
        'FontSize', font_size, 'FontWeight', 'bold', 'FontName', 'SimHei', 'Color', 'white');
    hold off;
    frame = getframe(gca);
    pr = frame.cdata;
    close(fig);

    if size(pr,1) > render_h, pr = pr(1:render_h, :, :); end
    if size(pr,2) > render_w, pr = pr(:, 1:render_w, :); end

    % 管道处理
    pg = compat('rgb2gray', pr);
    pe = compat('histeq', pg);
    pd = compat('medfilt2', pe, [3 3]);
    lv = compat('graythresh', pd);
    pbw = compat('im2bw', pd, lv);
    if mean(pbw(:)) > 0.5, pbw = ~pbw; end
    pbw = compat('bwareaopen', pbw, 8);

    CC = compat('bwconncomp', pbw);
    if CC.NumObjects == 0
        img_out = false(out_h, out_w);
        return;
    end
    [~, bi] = max(cellfun(@length, CC.PixelIdxList));
    [rows, cols] = ind2sub(size(pbw), CC.PixelIdxList{bi});
    cr = pbw(min(rows):max(rows), min(cols):max(cols));

    img_out = compat('imresize', logical(cr), [out_h, out_w]);
    if ~islogical(img_out), img_out = img_out > 0.5; end
end
