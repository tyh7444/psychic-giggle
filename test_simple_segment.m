img = imread('teacher_photo_corrected.png');

[plate, rect] = plate_locate(img);
disp(['Plate rect: ', mat2str(rect)]);
disp(['Plate size: ', num2str(size(plate,1)), 'x', num2str(size(plate,2))]);

[chars, char_imgs, char_rects] = char_segment_simple(plate);
disp(['Chars found (simple): ', num2str(length(chars))]);

for i = 1:length(chars)
    c = chars{i};
    disp(['Char ', num2str(i), ': ', num2str(size(c,1)), 'x', num2str(size(c,2)), ', x=', num2str(char_rects(i,1))]);
end

disp('Done!');