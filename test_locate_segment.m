fid = fopen('locate_segment_output.txt', 'w');

img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

[plate, rect] = plate_locate(img);
fprintf(fid, 'Plate found: %dx%d\n', size(plate,1), size(plate,2));
fprintf(fid, 'Plate rect: %s\n', mat2str(rect));

[plate_straight, angle] = plate_straighten(plate);
fprintf(fid, 'After straighten: %dx%d, angle=%.1f\n', size(plate_straight,1), size(plate_straight,2), angle);

fprintf(fid, '\n=== Without straighten ===\n');
[chars1, char_imgs1, char_rects1] = char_segment_v2(plate);
fprintf(fid, 'Chars found: %d\n', length(chars1));
for i = 1:length(chars1)
    c = chars1{i};
    fprintf(fid, 'Char %d: %dx%d, x=%d\n', i, size(c,1), size(c,2), char_rects1(i,1));
end

fprintf(fid, '\n=== With straighten ===\n');
[chars2, char_imgs2, char_rects2] = char_segment_v2(plate_straight);
fprintf(fid, 'Chars found: %d\n', length(chars2));
for i = 1:length(chars2)
    c = chars2{i};
    fprintf(fid, 'Char %d: %dx%d, x=%d\n', i, size(c,1), size(c,2), char_rects2(i,1));
end

fclose(fid);
fprintf('Done!\n');