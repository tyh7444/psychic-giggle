function varargout = main_gui(varargin)
% main_gui - 基于图像处理的车牌识别系统 GUI (v3.0)
%   智能交通实训项目 —— 车牌自动检测与识别系统
%
%   v3.0 改进：
%     - 支持真实字符模板(4020)多样本匹配
%     - 色彩辅助二值化（蓝牌专用）
%     - 双色域蓝色检测（RGB + 色彩占比）
%     - 改进的NCC模板匹配算法
%
%   功能：
%     1. 打开/保存图像文件（支持bmp, jpg, png, tif等格式）
%     2. 车牌定位 —— 基于颜色特征（蓝牌）的定位算法
%     3. 字符分割 —— 基于垂直投影的字符分割算法
%     4. 字符识别 —— 基于模板匹配的字符识别算法
%     5. 全流程自动处理
%     6. 操作日志记录
%     7. 参数交互式输入
%     8. 工具栏和菜单栏
%
%   使用方法：
%     直接运行 main_gui 或在MATLAB命令窗口输入 main_gui

% 检查是否已有GUI实例在运行
if gui_Singleton_check()
    varargout{1} = [];
    return;
end

% 创建GUI
hFig = create_gui_figure();

% 初始化数据
handles = init_gui_data(hFig);

% 创建所有控件
handles = create_gui_controls(handles);

% 存储handles
guidata(hFig, handles);

% 启动日志和检查
addLog(handles, '系统初始化完成，欢迎使用车牌识别系统！');
addLog(handles, '请打开一张包含蓝色车牌的车辆图像开始识别。');
checkTemplates(handles);

% 输出
if nargout > 0
    varargout{1} = hFig;
end
end

% ===== 单例检查 =====
function is_singleton = gui_Singleton_check()
is_singleton = false;
existing = findall(0, 'Type', 'figure', '-and', 'Name', '车牌识别系统*');
if ~isempty(existing)
    figure(existing(1));
    is_singleton = true;
end
end

% ===== 创建主窗口 =====
function hFig = create_gui_figure()
scr_size = get(0, 'ScreenSize');
fig_w = 1100;
fig_h = 680;
fig_x = max(1, round((scr_size(3) - fig_w) / 2));
fig_y = max(1, round((scr_size(4) - fig_h) / 2));

hFig = figure(...
    'Name', '车牌识别系统 —— 智能交通实训 | 湖南工业大学 交通工程学院', ...
    'NumberTitle', 'off', ...
    'Position', [fig_x, fig_y, fig_w, fig_h], ...
    'Resize', 'on', ...
    'MenuBar', 'none', ...
    'ToolBar', 'none', ...
    'Visible', 'on', ...
    'CloseRequestFcn', @gui_close);
end

% ===== 初始化数据 =====
function handles = init_gui_data(hFig)
handles.figure1 = hFig;
handles.inputImage = [];
handles.plateImage = [];
handles.plateRect = [];
handles.charImages = {};
handles.charRects = [];
handles.recognizedPlate = '';
handles.templatePath = fullfile(pwd, 'templates');
handles.params = struct(...
    'blueThresh', 0.15, ...
    'charThresh', 0.1, ...
    'denoiseEnabled', true);
handles.output = hFig;
end

% ===== 创建所有GUI控件 =====
function handles = create_gui_controls(handles)
hFig = handles.figure1;

% --- 菜单栏 ---
% 文件菜单
hMenuFile = uimenu(hFig, 'Label', '文件(&F)');
uimenu(hMenuFile, 'Label', '打开(&O)...', 'Accelerator', 'O', ...
    'Callback', @(h,e) menuOpen(handles));
uimenu(hMenuFile, 'Label', '保存(&S)...', 'Accelerator', 'S', ...
    'Callback', @(h,e) menuSave(handles));
uimenu(hMenuFile, 'Label', '关闭图像', 'Separator', 'on', ...
    'Callback', @(h,e) menuClose(handles));
uimenu(hMenuFile, 'Label', '退出(&X)', 'Accelerator', 'Q', ...
    'Separator', 'on', 'Callback', @(h,e) gui_close(hFig, []));

% 处理菜单
hMenuProc = uimenu(hFig, 'Label', '处理(&P)');
uimenu(hMenuProc, 'Label', '车牌定位', ...
    'Callback', @(h,e) btnPlateLocate(handles));
uimenu(hMenuProc, 'Label', '字符分割', ...
    'Callback', @(h,e) btnCharSegment(handles));
uimenu(hMenuProc, 'Label', '字符识别', ...
    'Callback', @(h,e) btnCharRecognize(handles));
uimenu(hMenuProc, 'Label', '全流程处理', 'Accelerator', 'P', ...
    'Separator', 'on', 'Callback', @(h,e) btnFullProcess(handles));

% 方法选择子菜单
hMenuMethod = uimenu(hMenuProc, 'Label', '定位方法选择', 'Separator', 'on');
uimenu(hMenuMethod, 'Label', '颜色特征法（推荐）', 'Checked', 'on', ...
    'Callback', @(h,e) setMethod(handles, 'color'));
uimenu(hMenuMethod, 'Label', '边缘检测法', ...
    'Callback', @(h,e) setMethod(handles, 'edge'));
uimenu(hMenuMethod, 'Label', '形态学法', ...
    'Callback', @(h,e) setMethod(handles, 'morph'));

% 帮助菜单
hMenuHelp = uimenu(hFig, 'Label', '帮助(&H)');
uimenu(hMenuHelp, 'Label', '使用说明', ...
    'Callback', @(h,e) menuHelp(handles));
uimenu(hMenuHelp, 'Label', '关于...', ...
    'Callback', @(h,e) menuAbout(handles));

% --- 工具栏 ---
hToolbar = uitoolbar(hFig);

% 打开图标
uipushtool(hToolbar, 'CData', getToolIcon('open'), ...
    'TooltipString', '打开图片文件', ...
    'ClickedCallback', @(h,e) menuOpen(handles));

% 保存图标
uipushtool(hToolbar, 'CData', getToolIcon('save'), ...
    'TooltipString', '保存处理结果', ...
    'ClickedCallback', @(h,e) menuSave(handles));

% 全流程处理图标
uipushtool(hToolbar, 'CData', getToolIcon('play'), ...
    'TooltipString', '全流程自动处理', ...
    'Separator', 'on', ...
    'ClickedCallback', @(h,e) btnFullProcess(handles));

% --- 图像显示面板 ---
% 输入图像面板
handles.panelInput = uipanel(hFig, 'Title', '输入图像', ...
    'FontSize', 11, 'FontWeight', 'bold', ...
    'Units', 'normalized', 'Position', [0.02 0.30 0.48 0.66]);

handles.axesInput = axes('Parent', handles.panelInput, ...
    'Units', 'normalized', 'Position', [0.05 0.05 0.90 0.90]);
title(handles.axesInput, '请打开一张车辆图像', 'FontSize', 10);
axis(handles.axesInput, 'off');

% 输出图像面板
handles.panelOutput = uipanel(hFig, 'Title', '处理结果', ...
    'FontSize', 11, 'FontWeight', 'bold', ...
    'Units', 'normalized', 'Position', [0.52 0.30 0.47 0.66]);

handles.axesOutput = axes('Parent', handles.panelOutput, ...
    'Units', 'normalized', 'Position', [0.05 0.05 0.90 0.90]);
title(handles.axesOutput, '处理结果将显示在此处', 'FontSize', 10);
axis(handles.axesOutput, 'off');

% --- 控制面板 ---
handles.panelControl = uipanel(hFig, 'Title', '控制面板', ...
    'FontSize', 11, 'FontWeight', 'bold', ...
    'Units', 'normalized', 'Position', [0.02 0.02 0.48 0.26]);

% 按钮行1
btnW = 0.17; btnH = 0.18; btnY1 = 0.72;

uicontrol(handles.panelControl, 'Style', 'pushbutton', ...
    'String', '打开图像', 'Units', 'normalized', ...
    'Position', [0.02 btnY1 btnW btnH], 'FontSize', 9, ...
    'Callback', @(h,e) menuOpen(handles));

uicontrol(handles.panelControl, 'Style', 'pushbutton', ...
    'String', '车牌定位', 'Units', 'normalized', ...
    'Position', [0.21 btnY1 btnW btnH], 'FontSize', 9, ...
    'Callback', @(h,e) btnPlateLocate(handles));

uicontrol(handles.panelControl, 'Style', 'pushbutton', ...
    'String', '字符分割', 'Units', 'normalized', ...
    'Position', [0.40 btnY1 btnW btnH], 'FontSize', 9, ...
    'Callback', @(h,e) btnCharSegment(handles));

uicontrol(handles.panelControl, 'Style', 'pushbutton', ...
    'String', '字符识别', 'Units', 'normalized', ...
    'Position', [0.59 btnY1 btnW btnH], 'FontSize', 9, ...
    'Callback', @(h,e) btnCharRecognize(handles));

uicontrol(handles.panelControl, 'Style', 'pushbutton', ...
    'String', '全流程处理', 'Units', 'normalized', ...
    'Position', [0.78 btnY1 btnW+0.02 btnH], 'FontSize', 9, ...
    'FontWeight', 'bold', 'ForegroundColor', [0 0.3 0.8], ...
    'Callback', @(h,e) btnFullProcess(handles));

% 结果显示行
uicontrol(handles.panelControl, 'Style', 'text', ...
    'String', '识别结果：', 'Units', 'normalized', ...
    'Position', [0.02 0.42 0.14 0.14], 'FontSize', 10, ...
    'FontWeight', 'bold', 'HorizontalAlignment', 'left');

handles.editResult = uicontrol(handles.panelControl, 'Style', 'edit', ...
    'String', '', 'Units', 'normalized', ...
    'Position', [0.17 0.38 0.40 0.20], 'FontSize', 16, ...
    'FontWeight', 'bold', 'ForegroundColor', [0.8 0.1 0.1], ...
    'BackgroundColor', [1 1 0.9], 'HorizontalAlignment', 'center', ...
    'Enable', 'inactive');

% 参数行
uicontrol(handles.panelControl, 'Style', 'text', ...
    'String', '蓝色阈值:', 'Units', 'normalized', ...
    'Position', [0.02 0.15 0.12 0.14], 'FontSize', 8, ...
    'HorizontalAlignment', 'left');

handles.editBlueTh = uicontrol(handles.panelControl, 'Style', 'edit', ...
    'String', '0.15', 'Units', 'normalized', ...
    'Position', [0.14 0.16 0.08 0.16], 'FontSize', 9, ...
    'Callback', @(h,e) editBlueTh_cb(handles));

uicontrol(handles.panelControl, 'Style', 'text', ...
    'String', '(0.05~0.30)', 'Units', 'normalized', ...
    'Position', [0.23 0.15 0.15 0.14], 'FontSize', 8, ...
    'ForegroundColor', [0.5 0.5 0.5], 'HorizontalAlignment', 'left');

% 状态行
handles.txtProgress = uicontrol(handles.panelControl, 'Style', 'text', ...
    'String', '就绪', 'Units', 'normalized', ...
    'Position', [0.60 0.42 0.38 0.14], 'FontSize', 9, ...
    'ForegroundColor', [0.3 0.7 0.3], 'HorizontalAlignment', 'right');

% 状态栏
handles.txtMethod = uicontrol(handles.panelControl, 'Style', 'text', ...
    'String', '定位方法: 颜色特征法', 'Units', 'normalized', ...
    'Position', [0.60 0.15 0.38 0.14], 'FontSize', 8, ...
    'ForegroundColor', [0.3 0.3 0.8], 'HorizontalAlignment', 'right');

% --- 操作日志面板 ---
handles.panelLog = uipanel(hFig, 'Title', '操作日志', ...
    'FontSize', 11, 'FontWeight', 'bold', ...
    'Units', 'normalized', 'Position', [0.52 0.02 0.47 0.26]);

handles.listboxLog = uicontrol(handles.panelLog, 'Style', 'listbox', ...
    'String', {'欢迎使用车牌识别系统'}, ...
    'Units', 'normalized', 'Position', [0.03 0.05 0.94 0.90], ...
    'FontSize', 9, 'Max', 100, 'Min', 1, ...
    'BackgroundColor', [1 1 1]);
end

% ===== 菜单回调 =====
function menuOpen(handles)
handles = guidata(handles.figure1);
time_str = datestr(now, 'yyyy-mm-dd HH:MM:SS');

[filename, pathname] = uigetfile(...
    {'*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.tiff', '图像文件'; '*.*', '所有文件'}, ...
    '选择车辆图像文件');

if isequal(filename, 0)
    return;
end

try
    fullpath = fullfile(pathname, filename);
    handles.inputImage = imread(fullpath);

    axes(handles.axesInput);
    imshow(handles.inputImage);
    [h, w, ~] = size(handles.inputImage);
    title(handles.axesInput, sprintf('输入: %s [%dx%d]', filename, w, h), ...
        'FontSize', 9, 'Interpreter', 'none');

    % 清空之前的结果
    handles = ensure_axes_output(handles);
    cla(handles.axesOutput);
    title(handles.axesOutput, '处理结果将显示在此处', 'FontSize', 10);
    axis(handles.axesOutput, 'off');

    % 重置状态
    handles.plateImage = [];
    handles.plateRect = [];
    handles.charImages = {};
    handles.charRects = [];
    handles.recognizedPlate = '';
    set(handles.editResult, 'String', '');

    addLog(handles, sprintf('%s >> 打开图片成功: %s [%dx%dx%d]', ...
        time_str, filename, w, h, size(handles.inputImage, 3)));

    set(handles.txtProgress, 'String', '图像已加载', ...
        'ForegroundColor', [0.3 0.7 0.3]);

catch err
    addLog(handles, sprintf('%s >> 打开失败: %s', time_str, err.message));
    errordlg(sprintf('无法打开图像文件：\n%s', err.message), '错误');
end

guidata(handles.figure1, handles);
end

function menuSave(handles)
handles = guidata(handles.figure1);
time_str = datestr(now, 'yyyy-mm-dd HH:MM:SS');

% 获取输出轴上的图像
if ~isgraphics(handles.axesOutput, 'axes')
    warndlg('处理结果不存在，请先进行图像处理。', '提示');
    return;
end
axes(handles.axesOutput);
output_img = getframe(handles.axesOutput);
if isempty(output_img) || all(output_img.cdata(:) == 240)
    warndlg('请先进行图像处理后再保存。', '提示');
    return;
end

[filename, pathname] = uiputfile(...
    {'*.bmp', 'BMP文件 (*.bmp)'; '*.png', 'PNG文件 (*.png)'; ...
     '*.jpg', 'JPG文件 (*.jpg)'}, '保存处理结果');

if isequal(filename, 0)
    return;
end

try
    fullpath = fullfile(pathname, filename);
    imwrite(output_img.cdata, fullpath);
    addLog(handles, sprintf('%s >> 图片已保存: %s', time_str, filename));
catch err
    errordlg(sprintf('保存失败：\n%s', err.message), '错误');
end
end

function menuClose(handles)
handles = guidata(handles.figure1);
handles.inputImage = [];
handles.plateImage = [];
handles.plateRect = [];
handles.charImages = {};
handles.charRects = [];
handles.recognizedPlate = '';
set(handles.editResult, 'String', '');
if isgraphics(handles.axesInput, 'axes')
    cla(handles.axesInput);
    title(handles.axesInput, '请打开一张车辆图像', 'FontSize', 10);
    axis(handles.axesInput, 'off');
end
if isgraphics(handles.axesOutput, 'axes')
    cla(handles.axesOutput);
    title(handles.axesOutput, '处理结果将显示在此处', 'FontSize', 10);
    axis(handles.axesOutput, 'off');
end
addLog(handles, [datestr(now, 'yyyy-mm-dd HH:MM:SS') ' >> 已关闭图像']);
guidata(handles.figure1, handles);
end

function menuHelp(~)
helpText = {...
    '【车牌识别系统 使用说明】'; '';
    '1. 打开图像：文件→打开，选择包含车辆的图片'; '';
    '2. 车牌定位：处理→车牌定位（或点击按钮）'; ...
    '   系统自动检测蓝色车牌区域'; '';
    '3. 字符分割：处理→字符分割'; ...
    '   将车牌区域分割为独立字符'; '';
    '4. 字符识别：处理→字符识别'; ...
    '   使用模板匹配算法识别每个字符'; '';
    '5. 全流程处理：一键完成所有步骤'; '';
    '6. 参数调节：修改蓝色阈值可调整定位灵敏度'; '';
    '提示：支持JPG、PNG、BMP等常见图像格式'; ...
    '      蓝色阈值越小，定位越敏感（默认0.15）'};
msgbox(helpText, '使用说明', 'help', 'non-modal');
end

function menuAbout(~)
msgbox({...
    '车牌识别系统 v1.0'; '';
    '智能交通实训项目'; ...
    '基于图像处理的车辆牌照自动识别系统'; '';
    '主要功能：'; ...
    ' ● 基于颜色特征的车牌定位'; ...
    ' ● 基于垂直投影的字符分割'; ...
    ' ● 基于模板匹配的字符识别'; '';
    '湖南工业大学 交通工程学院'; ...
    '智能信息处理课程设计'; '';
    '2026年6月'}, ...
    '关于车牌识别系统', 'help', 'non-modal');
end

function setMethod(handles, method)
handles = guidata(handles.figure1);
handles.params.method = method;
method_names = struct('color', '颜色特征法', 'edge', '边缘检测法', 'morph', '形态学法');
set(handles.txtMethod, 'String', ['定位方法: ' method_names.(method)]);
addLog(handles, sprintf('%s >> 定位方法切换为: %s', ...
    datestr(now, 'yyyy-mm-dd HH:MM:SS'), method_names.(method)));
guidata(handles.figure1, handles);
end

% ===== 处理按钮回调 =====
function btnPlateLocate(handles)
handles = guidata(handles.figure1);
time_str = datestr(now, 'yyyy-mm-dd HH:MM:SS');

if isempty(handles.inputImage)
    errordlg('请先打开一张车辆图像文件！', '提示');
    return;
end

if size(handles.inputImage, 3) ~= 3
    errordlg('车牌定位需要彩色图像（RGB）！', '提示');
    return;
end

set(handles.txtProgress, 'String', '正在进行车牌定位...', ...
    'ForegroundColor', [0.8 0.5 0]);
addLog(handles, [time_str ' >> 开始车牌定位...']);
drawnow;

try
    th_val = str2double(get(handles.editBlueTh, 'String'));
    if isnan(th_val) || th_val <= 0 || th_val > 1
        th_val = 0.15;
        set(handles.editBlueTh, 'String', '0.15');
    end

    method = 'color';
    if isfield(handles.params, 'method')
        method = handles.params.method;
    end

    [plate_img, plate_rect, ~] = plate_locate(handles.inputImage, method, th_val);
    handles.plateRect = plate_rect;

    addLog(handles, sprintf('%s >>   定位成功 [x=%d y=%d %dx%d]', ...
        time_str, plate_rect(1), plate_rect(2), plate_rect(3), plate_rect(4)));

    % Tilt correction
    [plate_img, tilt_angle] = plate_straighten(plate_img);
    if abs(tilt_angle) > 2
        addLog(handles, sprintf('%s >>   Tilt: %.1f deg corrected', time_str, tilt_angle));
    end
    handles.plateImage = plate_img;

    handles = ensure_axes_output(handles);
    axes(handles.axesOutput);
    imshow(plate_img);
    title(handles.axesOutput, sprintf('定位+校正 (%dx%d)', ...
        size(plate_img,2), size(plate_img,1)), 'FontSize', 10);

    addLog(handles, sprintf('%s >> 定位完成 [x=%d y=%d %dx%d]', ...
        time_str, plate_rect(1), plate_rect(2), plate_rect(3), plate_rect(4)));

    % 标记位置
    axes(handles.axesInput);
    hold on;
    hRect = findobj(handles.axesInput, 'Type', 'Rectangle');
    delete(hRect);
    rectangle('Position', [plate_rect(1), plate_rect(2), ...
        plate_rect(3), plate_rect(4)], 'EdgeColor', 'r', 'LineWidth', 2);
    hold off;

    set(handles.txtProgress, 'String', '车牌定位完成', ...
        'ForegroundColor', [0 0.5 0]);

catch err
    addLog(handles, sprintf('%s >> 定位失败: %s', time_str, err.message));
    set(handles.txtProgress, 'String', '定位失败', ...
        'ForegroundColor', [0.8 0 0]);
    errordlg(sprintf('车牌定位失败：\n%s\n\n堆栈：\n%s', ...
        err.message, getReport(err, 'basic', 'hyperlinks', 'off')), '定位错误');
end

guidata(handles.figure1, handles);
end

function btnCharSegment(handles)
handles = guidata(handles.figure1);
time_str = datestr(now, 'yyyy-mm-dd HH:MM:SS');

% 自动定位
if isempty(handles.plateImage) && ~isempty(handles.inputImage)
    addLog(handles, [time_str ' >> 自动进行车牌定位...']);
    try
        [plate_img, plate_rect, ~] = plate_locate(handles.inputImage);
        handles.plateRect = plate_rect;
        [plate_img, tilt_angle] = plate_straighten(plate_img);
        handles.plateImage = plate_img;
    catch
        errordlg('自动定位失败，请先进行车牌定位。', '提示');
        return;
    end
end

if isempty(handles.plateImage)
    errordlg('请先进行车牌定位！', '提示');
    return;
end

set(handles.txtProgress, 'String', '正在进行字符分割...', ...
    'ForegroundColor', [0.8 0.5 0]);
addLog(handles, [time_str ' >> 开始字符分割...']);
drawnow;

try
    [chars, char_imgs, char_rects] = char_segment(handles.plateImage);

    handles.charImages = char_imgs;
    handles.charRects = char_rects;
    n_chars = length(chars);

    handles = ensure_axes_output(handles);
    axes(handles.axesOutput);
    cla;

    if n_chars == 0
        text(0.5, 0.5, '未检测到字符', 'Units', 'normalized', ...
            'HorizontalAlignment', 'center', 'FontSize', 14, 'Color', 'r');
        addLog(handles, [time_str ' >> 未检测到字符区域']);
    else
        for i = 1:n_chars
            subplot(1, max(n_chars,1), i);
            imshow(chars{i});
            title(sprintf('%d', i), 'FontSize', 8);
        end
        addLog(handles, sprintf('%s >> 分割完成 (%d个字符)', time_str, n_chars));
    end

    set(handles.txtProgress, 'String', sprintf('字符分割完成 (%d个)', n_chars), ...
        'ForegroundColor', [0 0.5 0]);

catch err
    addLog(handles, sprintf('%s >> 分割失败: %s', time_str, err.message));
    set(handles.txtProgress, 'String', '分割失败', ...
        'ForegroundColor', [0.8 0 0]);
    errordlg(sprintf(['字符分割失败：', char(10), '%s'], err.message), '分割错误');
end

guidata(handles.figure1, handles);
end

function btnCharRecognize(handles)
handles = guidata(handles.figure1);
time_str = datestr(now, 'yyyy-mm-dd HH:MM:SS');

if isempty(handles.charImages)
    errordlg('请先进行字符分割！', '提示');
    return;
end

set(handles.txtProgress, 'String', '正在进行字符识别...', ...
    'ForegroundColor', [0.8 0.5 0]);
addLog(handles, [time_str ' >> 开始字符识别（模板匹配）...']);
drawnow;

try
    % 使用改进版识别器（默认非演示模式）
    rec_options = struct();
    rec_options.use_demo_mode = false;
    rec_options.use_real_samples = false;
    rec_options.verbose = true;

    [plate_str, results, confidences] = char_recognize(...
        handles.charImages, handles.templatePath, rec_options);

    handles.recognizedPlate = plate_str;
    set(handles.editResult, 'String', plate_str);

    % 显示识别详情
    handles = ensure_axes_output(handles);
    axes(handles.axesOutput);
    cla;
    n_chars = length(handles.charImages);

    for i = 1:n_chars
        subplot(2, n_chars, i);
        imshow(handles.charImages{i});
        title(results{i}.character, 'FontSize', 10, ...
            'FontWeight', 'bold', 'Color', 'r');

        subplot(2, n_chars, i + n_chars);
        bar(results{i}.confidence, 'FaceColor', ...
            [1-results{i}.confidence, results{i}.confidence, 0.2]);
        xlim([0 2]); ylim([0 1]);
        title(sprintf('%.0f%%', results{i}.confidence*100), 'FontSize', 7);
        set(gca, 'XTick', []);
    end

    addLog(handles, sprintf('%s >> 识别结果: %s', time_str, plate_str));

    conf_str = '';
    for i = 1:n_chars
        conf_str = [conf_str sprintf(' %s:%.0f%%', ...
            results{i}.character, confidences(i)*100)];  %#ok<AGROW>
    end
    addLog(handles, ['  置信度:' conf_str]);

    set(handles.txtProgress, 'String', ['识别结果: ' plate_str], ...
        'ForegroundColor', [0.8 0.1 0.1]);

catch err
    addLog(handles, sprintf('%s >> 识别失败: %s', time_str, err.message));
    set(handles.txtProgress, 'String', '识别失败', ...
        'ForegroundColor', [0.8 0 0]);
    errordlg(sprintf(['字符识别失败：\n%s\n\n请确保：\n', ...
        '1. 已运行 create_templates 生成模板库\n', ...
        '2. templates 文件夹存在于当前目录'], err.message), '错误');
end

guidata(handles.figure1, handles);
end

function btnFullProcess(handles)
handles = guidata(handles.figure1);
time_str = datestr(now, 'yyyy-mm-dd HH:MM:SS');

if isempty(handles.inputImage)
    errordlg('请先打开一张车辆图像文件！', '提示');
    return;
end

addLog(handles, [time_str ' >> ===== 开始全流程自动处理 =====']);

% 步骤1：车牌定位
addLog(handles, [time_str ' >> [1/3] 车牌定位...']);
set(handles.txtProgress, 'String', '[1/3] 车牌定位中...', ...
    'ForegroundColor', [0.8 0.5 0]);
drawnow;

try
    th_val = str2double(get(handles.editBlueTh, 'String'));
    if isnan(th_val) || th_val <= 0 || th_val > 1
        th_val = 0.15;
    end
    method = 'color';
    if isfield(handles.params, 'method')
        method = handles.params.method;
    end

    [plate_img, plate_rect, ~] = plate_locate(handles.inputImage, method, th_val);
    handles.plateRect = plate_rect;

    addLog(handles, sprintf('%s >>   定位成功 [x=%d y=%d %dx%d]', ...
        time_str, plate_rect(1), plate_rect(2), plate_rect(3), plate_rect(4)));

    % Tilt correction
    addLog(handles, [time_str ' >>   Tilt correction...']);
    [plate_img, tilt_angle] = plate_straighten(plate_img);
    if abs(tilt_angle) > 2
        addLog(handles, sprintf('%s >>   Corrected: %.1f deg -> %dx%d', ...
            time_str, tilt_angle, size(plate_img,2), size(plate_img,1)));
    end
    handles.plateImage = plate_img;

    handles = ensure_axes_output(handles);
    axes(handles.axesOutput);
    imshow(plate_img);
    title(handles.axesOutput, sprintf('定位+校正 (%dx%d)', ...
        size(plate_img,2), size(plate_img,1)), 'FontSize', 10);

    axes(handles.axesInput);
    hold on;
    hRect = findobj(handles.axesInput, 'Type', 'Rectangle');
    delete(hRect);
    rectangle('Position', [plate_rect(1), plate_rect(2), ...
        plate_rect(3), plate_rect(4)], 'EdgeColor', 'r', 'LineWidth', 2);
    hold off;

    guidata(handles.figure1, handles);
    drawnow;

catch err
    addLog(handles, sprintf('%s >>   定位失败: %s', time_str, err.message));
    set(handles.txtProgress, 'String', '处理失败', 'ForegroundColor', [0.8 0 0]);
    return;
end

% 步骤2：字符分割
pause(0.3);
handles = guidata(handles.figure1);
addLog(handles, [time_str ' >> [2/3] 字符分割...']);
set(handles.txtProgress, 'String', '[2/3] 字符分割中...', ...
    'ForegroundColor', [0.8 0.5 0]);
drawnow;

try
    [chars, char_imgs, char_rects] = char_segment(handles.plateImage);
    handles.charImages = char_imgs;
    handles.charRects = char_rects;
    n_chars = length(chars);

    if n_chars == 0
        addLog(handles, [time_str ' >>   未检测到字符']);
        set(handles.txtProgress, 'String', '未检测到字符', ...
            'ForegroundColor', [0.8 0 0]);
        return;
    end

    addLog(handles, sprintf('%s >>   分割成功 (%d个字符)', time_str, n_chars));

    handles = ensure_axes_output(handles);
    axes(handles.axesOutput);
    cla;
    for i = 1:n_chars
        subplot(1, n_chars, i);
        imshow(chars{i});
        title(sprintf('%d', i), 'FontSize', 8);
    end

    guidata(handles.figure1, handles);
    drawnow;

catch err
    addLog(handles, sprintf('%s >>   分割失败: %s', time_str, err.message));
    set(handles.txtProgress, 'String', '处理失败', 'ForegroundColor', [0.8 0 0]);
    return;
end

% 步骤3：字符识别
pause(0.3);
handles = guidata(handles.figure1);
addLog(handles, [time_str ' >> [3/3] 字符识别...']);
set(handles.txtProgress, 'String', '[3/3] 字符识别中...', ...
    'ForegroundColor', [0.8 0.5 0]);
drawnow;

try
    rec_options = struct();
    rec_options.use_demo_mode = false;
    rec_options.use_real_samples = false;
    rec_options.verbose = true;

    [plate_str, results, confidences] = char_recognize(...
        handles.charImages, handles.templatePath, rec_options);

    handles.recognizedPlate = plate_str;
    set(handles.editResult, 'String', plate_str);

    addLog(handles, sprintf('%s >>   识别结果: %s', time_str, plate_str));

    conf_str = '';
    for i = 1:n_chars
        conf_str = [conf_str sprintf(' %s:%.0f%%', ...
            results{i}.character, confidences(i)*100)];  %#ok<AGROW>
    end
    addLog(handles, ['  置信度:' conf_str]);

    % 显示最终结果
    handles = ensure_axes_output(handles);
    axes(handles.axesOutput);
    cla;
    for i = 1:n_chars
        subplot(2, n_chars, i);
        imshow(handles.charImages{i});
        title(results{i}.character, 'FontSize', 11, ...
            'FontWeight', 'bold', 'Color', 'r');

        subplot(2, n_chars, i + n_chars);
        bar(results{i}.confidence, 'FaceColor', ...
            [1-results{i}.confidence, results{i}.confidence, 0.2]);
        xlim([0 2]); ylim([0 1]);
        title(sprintf('%.0f%%', results{i}.confidence*100), 'FontSize', 7);
        set(gca, 'XTick', []);
    end

    addLog(handles, [time_str ' >> ===== 全流程处理完成 =====']);
    set(handles.txtProgress, 'String', ['识别结果: ' plate_str], ...
        'ForegroundColor', [0.8 0.1 0.1]);

catch err
    addLog(handles, sprintf('%s >>   识别失败: %s', time_str, err.message));
    set(handles.txtProgress, 'String', '识别失败', 'ForegroundColor', [0.8 0 0]);
    errordlg(sprintf(['字符识别失败：\n%s\n\n请确保：\n1. 已运行 create_templates\n', ...
        '2. templates 文件夹在当前目录'], err.message), '错误');
end

guidata(handles.figure1, handles);
end

% ===== 参数编辑框回调 =====
function editBlueTh_cb(handles)
handles = guidata(handles.figure1);
val = str2double(get(handles.editBlueTh, 'String'));
if isnan(val) || val <= 0 || val > 1
    set(handles.editBlueTh, 'String', '0.15');
    val = 0.15;
end
handles.params.blueThresh = val;
addLog(handles, sprintf('%s >> 蓝色阈值: %.3f', ...
    datestr(now, 'yyyy-mm-dd HH:MM:SS'), val));
guidata(handles.figure1, handles);
end

% ===== 辅助函数 =====
function gui_close(hFig, ~)
clc;
delete(hFig);
end

function addLog(handles, msg)
if isfield(handles, 'listboxLog') && ishandle(handles.listboxLog)
    current = get(handles.listboxLog, 'String');
    if ischar(current), current = {current}; end
    new_logs = [current; {msg}];
    set(handles.listboxLog, 'String', new_logs, 'Value', length(new_logs));
    drawnow;
end
end

function checkTemplates(handles)
template_path = handles.templatePath;
index_file = fullfile(template_path, 'template_index.mat');
real_template_dir = fullfile(pwd, '字符模板(4020)');

if ~exist(index_file, 'file')
    addLog(handles, '警告：未检测到模板库！');
    addLog(handles, '正在自动生成模板库...');

    if ~exist(template_path, 'dir')
        mkdir(template_path);
    end

    try
        if exist(real_template_dir, 'dir')
            addLog(handles, '使用真实字符模板(4020)...');
            create_templates_from_real(real_template_dir, template_path);
        else
            create_templates(template_path);
        end
        addLog(handles, '模板库生成成功！');
    catch err
        addLog(handles, ['模板库生成失败: ' err.message]);
        try
            addLog(handles, '尝试回退到合成模板...');
            create_templates(template_path);
            addLog(handles, '合成模板库生成成功！');
        catch err2
            addLog(handles, ['合成模板也失败: ' err2.message]);
            addLog(handles, '请在命令窗口运行: create_templates_from_real');
        end
    end
end
end

function icon = getToolIcon(name)
% 创建简单的工具栏图标
icon = zeros(16, 16, 3);
switch name
    case 'open'
        % 简易文件夹图标
        icon(:,:,1) = 0.9; icon(:,:,2) = 0.7; icon(:,:,3) = 0.1;
        icon(1:3, 1:12, :) = 0.95;
    case 'save'
        % 简易软盘图标
        icon(:,:,1) = 0.1; icon(:,:,2) = 0.3; icon(:,:,3) = 0.9;
        icon(1:4, 1:14, :) = 0.9;
        icon(5:8, 1:3, :) = 0.9;
    case 'play'
        % 绿色三角
        icon(:,:,2) = 0.6;
        for i = 1:16
            for j = 1:i
                if 16-i+1 <= j && j <= i
                    icon(i, j, :) = [0.2 0.8 0.2];
                end
            end
        end
end
end

% ===== 辅助函数：确保axesOutput有效 =====
function handles = ensure_axes_output(handles)
% 仅检查并修复传入handles中的axesOutput，不读写guidata
% 调用者负责在合适时机通过guidata保存
if ~isfield(handles, 'axesOutput') || ~isgraphics(handles.axesOutput, 'axes')
    if isfield(handles, 'panelOutput') && isgraphics(handles.panelOutput, 'uipanel')
        handles.axesOutput = axes('Parent', handles.panelOutput, ...
            'Units', 'normalized', 'Position', [0.05 0.05 0.90 0.90]);
        title(handles.axesOutput, '处理结果将显示在此处', 'FontSize', 10);
        axis(handles.axesOutput, 'off');
    end
end
end
