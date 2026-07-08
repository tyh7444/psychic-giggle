fid = fopen('bwconncomp_builtin_output.txt', 'w');

fprintf(fid, 'Step 1: Creating test image...\n');
test_img = zeros(100, 100);
test_img(20:40, 20:40) = 1;
test_img(60:80, 60:80) = 1;
test_img(50:50, 50:50) = 1;

fprintf(fid, 'Step 2: Testing bwconncomp...\n');
fprintf(fid, 'Test image sum: %d\n', sum(test_img(:)));

CC = bwconncomp(test_img);

fprintf(fid, 'Step 3: Done! NumObjects: %d\n', CC.NumObjects);

fclose(fid);
fprintf('Done!\n');
