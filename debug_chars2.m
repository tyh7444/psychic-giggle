fprintf('Starting debug...\n');

img = imread('teacher_photo_corrected.png');
fprintf('Image loaded: %dx%d\n', size(img,1), size(img,2));

plate_img = img(21:21+96-1, 49:49+271-1, :);
fprintf('Plate region: %dx%d\n', size(plate_img,1), size(plate_img,2));

plate_gray = rgb2gray(plate_img);

gray_mean = mean(double(plate_gray(:)));
fprintf('Gray mean: %.2f\n', gray_mean);

bw5 = double(plate_gray) > gray_mean * 0.8;
fprintf('BW5 white ratio: %.4f\n', mean(bw5(:)));

imwrite(bw5, 'debug_bw5.png');
fprintf('Saved debug_bw5.png\n');

try
    [chars, char_imgs, char_rects] = char_segment(plate_img);
    fprintf('Chars count: %d\n', length(chars));
    
    for i = 1:length(chars)
        char_bw = chars{i};
        fprintf('Char %d: %dx%d, white=%d, ratio=%.4f\n', ...
            i, size(char_bw,1), size(char_bw,2), sum(char_bw(:)), mean(double(char_bw(:))));
        imwrite(char_bw, sprintf('debug_char2_%02d.png', i));
    end
catch ME
    fprintf('Error: %s\n', ME.message);
end

fprintf('Done.\n');
