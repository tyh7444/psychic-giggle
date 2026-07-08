img = imread('teacher_photo_corrected.png');
plate_img = img(21:21+96-1, 49:49+271-1, :);

[chars, char_imgs, char_rects] = char_segment(plate_img);

fprintf('Number of chars: %d\n', length(chars));

for i = 1:length(chars)
    char_bw = chars{i};
    fprintf('Char %d: size=[%dx%d], mean=%.4f, sum=%d\n', ...
        i, size(char_bw,1), size(char_bw,2), mean(double(char_bw(:))), sum(char_bw(:)));
    
    imwrite(char_bw, sprintf('debug_char_%02d.png', i));
end
