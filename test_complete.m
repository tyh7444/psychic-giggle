fid = fopen('complete_output.txt', 'w');

fprintf(fid, '=== 完整流程测试 ===\n\n');

fprintf(fid, 'Step 1: Loading image...\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n\n', size(img,1), size(img,2));

fprintf(fid, 'Step 2: Plate locating...\n');
[plate, rect] = plate_locate(img);
fprintf(fid, 'Plate found: %dx%d\n', size(plate,1), size(plate,2));
fprintf(fid, 'Plate rect: %s\n\n', mat2str(rect));

fprintf(fid, 'Step 3: Char segmenting...\n');
[chars, char_imgs, char_rects] = char_segment(plate);
fprintf(fid, 'Chars found: %d\n', length(chars));
for i = 1:length(chars)
    c = chars{i};
    fprintf(fid, '  Char %d: %dx%d, white=%.2f%%\n', ...
        i, size(c,1), size(c,2), mean(double(c(:)))*100);
end
fprintf(fid, '\n');

fprintf(fid, 'Step 4: Char recognizing...\n');
[plate_str, results, confidences] = char_recognize(char_imgs, [], struct('verbose', false));
fprintf(fid, 'Recognition result: %s\n', plate_str);
for i = 1:length(results)
    fprintf(fid, '  Char %d: %s (confidence=%.0f%%)\n', ...
        i, results{i}.character, confidences(i)*100);
end

fclose(fid);
fprintf('Output written to complete_output.txt\n');