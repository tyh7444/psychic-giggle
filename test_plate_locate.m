fid = fopen('plate_locate_output.txt', 'w');

fprintf(fid, 'Step 1: Loading image...\n');
img = imread('微信图片_20260702153322_526_65.png');
fprintf(fid, 'Image size: %dx%dx%d\n', size(img,1), size(img,2), size(img,3));

fprintf(fid, 'Step 2: Calling plate_locate...\n');
try
    [plate_img, plate_rect, blue_mask] = plate_locate(img, 'color', 0.15);
    fprintf(fid, 'Step 3: Done! Plate size: %dx%d\n', size(plate_img,1), size(plate_img,2));
    fprintf(fid, 'Plate rect: [%d, %d, %d, %d]\n', plate_rect(1), plate_rect(2), plate_rect(3), plate_rect(4));
catch err
    fprintf(fid, 'Error: %s\n', err.message);
    fprintf(fid, 'Stack:\n%s\n', getReport(err, 'basic', 'hyperlinks', 'off'));
end

fclose(fid);
fprintf('Done!\n');
