fid = fopen('plate_output.txt', 'w');

fprintf(fid, 'Loading image...\n');
img = imread('微信图片_20260702153322_525_65.png');
fprintf(fid, 'Image loaded: %dx%d\n', size(img,1), size(img,2));

fprintf(fid, 'Calling plate_locate...\n');
[plate, rect] = plate_locate(img);
fprintf(fid, 'Plate found: %dx%d\n', size(plate,1), size(plate,2));
fprintf(fid, 'Plate rect: %s\n', mat2str(rect));

fclose(fid);
fprintf('Done!\n');