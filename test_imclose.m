fid = fopen('imclose_output.txt', 'w');

fprintf(fid, 'Creating test image...\n');
test_img = zeros(100, 100);
test_img(40:60, 40:60) = 1;

fprintf(fid, 'Creating structuring element...\n');
se = strel('rectangle', [1, 5]);

fprintf(fid, 'Running imclose...\n');
result = imclose(test_img, se);

fprintf(fid, 'Done! Result size: %dx%d\n', size(result,1), size(result,2));

fclose(fid);
fprintf('Done!\n');
