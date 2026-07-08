img = imread('teacher_photo_corrected.png');
disp(['Image size: ', num2str(size(img,1)), 'x', num2str(size(img,2))]);

[plate, rect] = plate_locate(img);
disp(['Plate rect: ', mat2str(rect)]);
disp(['Plate size: ', num2str(size(plate,1)), 'x', num2str(size(plate,2))]);

try
    [chars, char_imgs, char_rects] = char_segment(plate);
    disp(['Chars found: ', num2str(length(chars))]);
    
    for i = 1:length(chars)
        c = chars{i};
        disp(['Char ', num2str(i), ': ', num2str(size(c,1)), 'x', num2str(size(c,2)), ', x=', num2str(char_rects(i,1))]);
    end
catch ME
    disp(['Error: ', ME.message]);
end

disp('Done!');