fid = fopen('debug_output.txt', 'w');

fprintf(fid, 'Loading image...\n');
img = imread('teacher_photo_corrected.png');
fprintf(fid, 'Image size: %dx%d\n', size(img,1), size(img,2));

plate = img(21:116, 49:319, :);
fprintf(fid, 'Plate size: %dx%d\n', size(plate,1), size(plate,2));

[r, g, b] = deal(plate(:, :, 1), plate(:, :, 2), plate(:, :, 3));
plate_gray = uint8(0.2989 * r + 0.5870 * g + 0.1140 * b);
[plate_h, plate_w] = size(plate_gray);
fprintf(fid, 'plate_h=%d, plate_w=%d\n', plate_h, plate_w);

bw = double(plate_gray) > 120;
fprintf(fid, 'BW created, sum=%d\n', sum(bw(:)));

col_sum = sum(bw, 1);
col_sum = col_sum / max(col_sum);
threshold = 0.08;
char_cols = col_sum > threshold;

fprintf(fid, 'char_cols: %d true out of %d\n', sum(char_cols), length(char_cols));

regions = [];
in_region = false;
start_col = 1;

for c = 1:plate_w
    if char_cols(c) && ~in_region
        in_region = true;
        start_col = c;
    elseif ~char_cols(c) && in_region
        in_region = false;
        if c - start_col >= 4
            regions = [regions; start_col, c-1];
        end
    end
end

if in_region && plate_w - start_col >= 4
    regions = [regions; start_col, plate_w];
end

fprintf(fid, 'Regions found: %d\n', size(regions, 1));
for i = 1:size(regions, 1)
    fprintf(fid, '  Region %d: %d-%d (w=%d)\n', i, regions(i,1), regions(i,2), regions(i,2)-regions(i,1)+1);
end

fclose(fid);
fprintf('Debug output written\n');