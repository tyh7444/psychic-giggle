% run.m - 车牌识别系统启动脚本 (v3.0)
%   一键启动车牌识别GUI系统
%   自动检测并使用真实字符模板(4020)
%
%   使用方法：
%     在MATLAB命令窗口输入: run
%     或直接双击此文件

clc;
fprintf('========================================\n');
fprintf('  车牌识别系统 v3.0 - 启动中...\n');
fprintf('  智能交通实训项目\n');
fprintf('  湖南工业大学 交通工程学院\n');
fprintf('========================================\n\n');

% 添加当前目录到路径
addpath(genpath(pwd));

% 检查模板库
template_path = fullfile(pwd, 'templates');
index_file = fullfile(template_path, 'template_index.mat');
real_template_dir = fullfile(pwd, '字符模板(4020)');

% 优先使用真实字符模板
if exist(real_template_dir, 'dir') && ...
   (~exist(index_file, 'file') || ...
    ~isfield(load(index_file), 'template_index') || ...
    ~strcmp(get_template_type(index_file), 'real_bmp'))

    fprintf('检测到真实字符模板(4020)，正在生成模板库...\n');
    fprintf('（此过程仅需执行一次）\n\n');

    try
        create_templates_from_real(real_template_dir, template_path);
        fprintf('✓ 真实模板库生成成功！\n\n');
    catch err
        fprintf('⚠ 真实模板生成失败: %s\n', err.message);
        fprintf('  回退到合成模板...\n');
        if ~exist(index_file, 'file')
            create_templates(template_path);
        end
    end
elseif ~exist(index_file, 'file')
    fprintf('检测到模板库不存在，正在自动生成...\n');
    create_templates(template_path);
else
    fprintf('模板库已就绪。\n');
end

% 启动GUI
fprintf('\n启动图形界面...\n');
main_gui;

fprintf('GUI已关闭。\n');

% ===== 辅助函数 =====
function t = get_template_type(index_file)
try
    data = load(index_file);
    if isfield(data, 'template_index') && isfield(data.template_index, 'type')
        t = data.template_index.type;
    else
        t = 'unknown';
    end
catch
    t = 'unknown';
end
end
