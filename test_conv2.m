fid = fopen('conv2_output.txt', 'w');

fprintf(fid, 'Test 1: Small image...\n');
small = rand(100, 100) > 0.5;
se = ones(5, 5);

tic;
result = conv2(double(small), double(se), 'same') > 0;
t = toc;
fprintf(fid, 'Small image: %.2f seconds\n', t);

fprintf(fid, 'Test 2: Plate-sized image...\n');
plate = rand(164, 473) > 0.5;

tic;
result = conv2(double(plate), double(se), 'same') > 0;
t = toc;
fprintf(fid, 'Plate image: %.2f seconds\n', t);

fclose(fid);
fprintf('Done!\n');
