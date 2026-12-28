# Featured store items. The attribute name is the item id; pname, version and licence come from the package.
{ pkgs, pkgsUnfree, packages }:
{
  categories = [
    { id = "recommended"; name = { en = "Recommended"; zh-CN = "推荐"; }; }
    { id = "office"; name = { en = "Browser & Office"; zh-CN = "浏览与办公"; }; }
    { id = "dev"; name = { en = "Development"; zh-CN = "开发"; }; }
    { id = "creative"; name = { en = "Creative & Media"; zh-CN = "创作与媒体"; }; }
    { id = "tools"; name = { en = "Terminal & Tools"; zh-CN = "终端与工具"; }; }
    { id = "oronix"; name = { en = "Oronix Curated"; zh-CN = "Oronix 特色"; }; }
  ];

  items = {
    doctor = {
      package = packages.doctor;
      name = { en = "Oronix Doctor"; zh-CN = "Oronix 系统体检"; };
      description = { en = "Zero-compile system diagnostics with 14 GPU, Wayland, audio, input & sandbox probes, bilingual fix guide, and local WebUI."; zh-CN = "零编译秒装系统体检工具：内置 14 项 GPU、Wayland、音频、输入与沙盒探针、中文修复指引与本地 WebUI。"; };
      categories = [ "recommended" "tools" "oronix" ];
      tags = [ "doctor" "diagnostics" "gpu" "wayland" "oronix" ];
    };
    wm-niri = {
      package = packages.wm-niri;
      name = { en = "Niri Desktop (oronix-wm-niri)"; zh-CN = "Niri 桌面 (oronix-wm-niri)"; };
      description = { en = "Official Niri-inspired horizontal scrolling Linux desktop workbench for Oronix with touch gestures, spring animations, and zero-copy compositing."; zh-CN = "Oronix 官方 Niri 风格横向卷轴桌面工作台，支持触控手势、弹簧动画与零拷贝硬件合成，安装后在应用列表点击即可启动。"; };
      categories = [ "recommended" "tools" "oronix" ];
      tags = [ "desktop" "wm" "niri" "window-manager" "wayland" "oronix" ];
    };
    kitty = {
      package = pkgs.kitty;
      name = { en = "Kitty Terminal"; zh-CN = "Kitty 终端"; };
      description = { en = "Fast, feature-rich GPU-accelerated terminal emulator with Wayland support and crisp font rendering."; zh-CN = "快速且功能丰富的 GPU 加速终端模拟器，原生支持 Wayland 与清晰字体渲染。"; };
      categories = [ "recommended" "tools" ];
      tags = [ "terminal" "gpu" "wayland" "cli" ];
    };
    pdfarranger = {
      package = pkgs.pdfarranger;
      name = { en = "PDF Arranger"; zh-CN = "PDF Arranger"; };
      description = { en = "Lightweight GTK app to merge, split, rotate, crop, and rearrange PDF pages with touch-friendly controls."; zh-CN = "轻量 GTK PDF 页面整理工具，轻松合并、拆分、旋转、裁剪和重排页面。"; };
      categories = [ "recommended" "office" ];
      tags = [ "pdf" "document" "gtk" "office" ];
    };
    gnome-text-editor = {
      package = pkgs.gnome-text-editor;
      name = { en = "GNOME Text Editor"; zh-CN = "GNOME 文本编辑器"; };
      description = { en = "Clean, modern GTK4 text editor with syntax highlighting, session restore, and narrow-screen adaptive layout."; zh-CN = "简洁现代的 GTK4 文本编辑器，支持语法高亮、会话恢复与窄屏自适应布局。"; };
      categories = [ "recommended" "tools" ];
      tags = [ "editor" "text" "gtk4" "notes" ];
    };
    libreoffice = {
      package = pkgs.libreoffice;
      name = { en = "LibreOffice"; zh-CN = "LibreOffice 办公套件"; };
      description = { en = "Open-source office productivity suite for documents, spreadsheets, slides, and drawings."; zh-CN = "开源办公套件，提供文档、电子表格、幻灯片与绘图等完整桌面办公能力。"; };
      categories = [ "recommended" "office" ];
      tags = [ "office" "foss" "writer" "calc" "impress" ];
    };
    xournalpp = {
      package = pkgs.xournalpp;
      name = { en = "Xournal++"; zh-CN = "Xournal++ 手写笔记"; };
      description = { en = "Handwriting note-taking and PDF annotation app with pressure-sensitive stylus support."; zh-CN = "支持压感手写笔的开源手写笔记与 PDF 批注软件，非常适合平板与触控屏。"; };
      categories = [ "recommended" "office" ];
      tags = [ "notes" "stylus" "pdf" "handwriting" ];
    };
    vscodium = {
      package = pkgs.vscodium;
      name = { en = "VSCodium"; zh-CN = "VSCodium 代码编辑器"; };
      description = { en = "Community-driven, telemetry-free build of Visual Studio Code with full extension ecosystem support."; zh-CN = "无遥测的开源版 VS Code，兼容丰富的编程语言插件与调试工作流。"; };
      categories = [ "recommended" "dev" ];
      tags = [ "ide" "code" "editor" "vscode" ];
    };
    zed-editor = {
      package = pkgs.zed-editor;
      name = { en = "Zed Editor"; zh-CN = "Zed 编辑器"; };
      description = { en = "High-performance GPU-rendered Rust code editor with fast LSP integration and low memory footprint."; zh-CN = "基于 Rust 与 GPU 渲染的高性能代码编辑器，启动迅捷、内置 LSP 且内存占用低。"; };
      categories = [ "recommended" "dev" ];
      tags = [ "editor" "code" "rust" "gpu" ];
    };
    blender = {
      package = pkgs.blender;
      name = { en = "Blender"; zh-CN = "Blender 3D 创作套件"; };
      description = { en = "Professional open-source 3D modeling, sculpting, animation, rendering, and video editing suite."; zh-CN = "专业开源 3D 建模、雕刻、动画、渲染与视频剪辑一体化创作套件。"; };
      categories = [ "recommended" "creative" ];
      tags = [ "3d" "modeling" "animation" "gpu" ];
    };
    krita = {
      package = pkgs.krita;
      name = { en = "Krita"; zh-CN = "Krita 数字绘画"; };
      description = { en = "Open-source digital painting and illustration studio built for styluses, brushes, and concept art."; zh-CN = "面向插画与概念设计的开源数字绘画软件，深度适配压感笔与专业笔刷引擎。"; };
      categories = [ "recommended" "creative" ];
      tags = [ "painting" "drawing" "stylus" "art" ];
    };
    gimp = {
      package = pkgs.gimp;
      name = { en = "GIMP"; zh-CN = "GIMP 图像编辑"; };
      description = { en = "GNU Image Manipulation Program for photo retouching, compositing, and raster graphics editing."; zh-CN = "功能强大的开源位图图像编辑器，支持照片精修、图层合成与格式转换。"; };
      categories = [ "recommended" "creative" ];
      tags = [ "image" "photo" "graphics" "editor" ];
    };
    celluloid = {
      package = pkgs.celluloid;
      name = { en = "Celluloid"; zh-CN = "Celluloid 视频播放器"; };
      description = { en = "Simple, clean GTK frontend for mpv with intuitive touch/mouse playback controls."; zh-CN = "基于 mpv 的简洁 GTK 视频播放器，界面现代且便于触控与鼠标操作。"; };
      categories = [ "recommended" "creative" ];
      tags = [ "video" "player" "mpv" "media" ];
    };
    firefox = {
      package = pkgs.firefox;
      name = { en = "Firefox"; zh-CN = "Firefox 浏览器"; };
      description = { en = "Privacy-focused desktop web browser with Wayland support and rich extension ecosystem."; zh-CN = "注重隐私的桌面网页浏览器，支持 Wayland 与丰富的扩展生态。"; };
      categories = [ "office" ];
      tags = [ "browser" "web" "mozilla" ];
    };
    chromium = {
      package = pkgs.chromium;
      name = { en = "Chromium"; zh-CN = "Chromium 浏览器"; };
      description = { en = "Open-source Blink/V8 web browser with full desktop DevTools and web app compatibility."; zh-CN = "开源桌面浏览器，具备完整的开发者工具与现代 Web 应用兼容性。"; };
      categories = [ "office" ];
      tags = [ "browser" "web" "devtools" ];
    };
    obsidian = {
      package = pkgsUnfree.obsidian;
      name = { en = "Obsidian"; zh-CN = "Obsidian 知识库"; };
      description = { en = "Local-first Markdown knowledge base with bidirectional links, graph view, and community plugins."; zh-CN = "本地优先的 Markdown 知识管理与双向链接笔记应用，支持图谱视图与海量插件。"; };
      categories = [ "office" ];
      tags = [ "notes" "markdown" "knowledge" "pkm" ];
    };
    okular = {
      package = pkgs.kdePackages.okular;
      name = { en = "Okular"; zh-CN = "Okular 文档阅读器"; };
      description = { en = "Versatile KDE universal document viewer supporting PDF, EPUB, DjVu, comics, and annotations."; zh-CN = "KDE 全能文档阅读器，支持 PDF、EPUB、DjVu、漫画阅读与批注。"; };
      categories = [ "office" ];
      tags = [ "pdf" "epub" "reader" "kde" ];
    };
    zathura = {
      package = pkgs.zathura;
      name = { en = "Zathura"; zh-CN = "Zathura 极简阅读器"; };
      description = { en = "Minimalist, keyboard-driven PDF and document viewer with instant startup and Vim-style navigation."; zh-CN = "极简键盘驱动的 PDF 文档阅读器，启动瞬间完成，支持 Vim 风格快捷键。"; };
      categories = [ "office" ];
      tags = [ "pdf" "reader" "minimal" "vim" ];
    };
    calibre = {
      package = pkgs.calibre;
      name = { en = "Calibre"; zh-CN = "Calibre 电子书管理"; };
      description = { en = "Comprehensive e-book library manager, format converter, editor, and desktop reader."; zh-CN = "全能电子书库管理、格式转换、元数据编辑与桌面阅读软件。"; };
      categories = [ "office" ];
      tags = [ "ebook" "epub" "library" "converter" ];
    };
    neovim = {
      package = pkgs.neovim;
      name = { en = "Neovim"; zh-CN = "Neovim"; };
      description = { en = "Hyperextensible Vim-based terminal editor with native Lua scripting and built-in LSP client."; zh-CN = "高度可扩展的终端代码编辑器，原生支持 Lua 配置与内置 LSP 客户端。"; };
      categories = [ "dev" ];
      tags = [ "editor" "vim" "cli" "lsp" ];
    };
    git = {
      package = pkgs.git;
      name = { en = "Git"; zh-CN = "Git 版本控制"; };
      description = { en = "Distributed version control system essential for software development and repository management."; zh-CN = "分布式版本控制系统，日常代码开发与仓库协作必备工具。"; };
      categories = [ "dev" ];
      tags = [ "vcs" "git" "cli" "dev" ];
    };
    ripgrep = {
      package = pkgs.ripgrep;
      name = { en = "ripgrep (rg)"; zh-CN = "ripgrep (rg)"; };
      description = { en = "Blazing-fast recursive text search tool that automatically respects .gitignore rules."; zh-CN = "超高速递归代码搜索工具，自动遵守 .gitignore 规则。"; };
      categories = [ "dev" ];
      tags = [ "search" "grep" "cli" "rust" ];
    };
    fd = {
      package = pkgs.fd;
      name = { en = "fd"; zh-CN = "fd 文件查找"; };
      description = { en = "Simple, fast, and user-friendly alternative to find with smart defaults and color output."; zh-CN = "简洁快速、默认友好的现代化 find 替代工具，支持彩色输出与忽略规则。"; };
      categories = [ "dev" ];
      tags = [ "find" "search" "cli" "rust" ];
    };
    tmux = {
      package = pkgs.tmux;
      name = { en = "tmux"; zh-CN = "tmux 终端复用器"; };
      description = { en = "Terminal multiplexer for split panes, persistent background sessions, and multi-window workflows."; zh-CN = "终端复用器，支持分屏、持久化后台会话与多窗口命令行工作流。"; };
      categories = [ "dev" ];
      tags = [ "terminal" "multiplexer" "cli" "session" ];
    };
    lazygit = {
      package = pkgs.lazygit;
      name = { en = "lazygit"; zh-CN = "lazygit"; };
      description = { en = "Intuitive terminal UI for Git staging, branching, interactive rebase, and diff review."; zh-CN = "直观高效的 Git 终端交互界面，轻松完成暂存、分支切换、变基与差异查看。"; };
      categories = [ "dev" ];
      tags = [ "git" "tui" "cli" "vcs" ];
    };
    python3 = {
      package = pkgs.python3;
      name = { en = "Python 3"; zh-CN = "Python 3"; };
      description = { en = "Versatile high-level programming language for scripting, automation, data analysis, and AI."; zh-CN = "通用高级编程语言，适用于脚本编写、自动化、数据分析与 AI 开发。"; };
      categories = [ "dev" ];
      tags = [ "python" "language" "runtime" "scripting" ];
    };
    nodejs = {
      package = pkgs.nodejs;
      name = { en = "Node.js"; zh-CN = "Node.js"; };
      description = { en = "JavaScript runtime powered by V8 with npm included for web and CLI tooling."; zh-CN = "基于 V8 引擎的 JavaScript 运行时（附带 npm），适用于前端与命令行工具链。"; };
      categories = [ "dev" ];
      tags = [ "javascript" "typescript" "npm" "runtime" ];
    };
    cargo = {
      package = pkgs.cargo;
      name = { en = "Cargo (Rust)"; zh-CN = "Cargo (Rust 工具链)"; };
      description = { en = "Rust package manager and build system for managing crates, building binaries, and running tests."; zh-CN = "Rust 包管理器与构建系统，负责依赖管理、项目编译与测试。"; };
      categories = [ "dev" ];
      tags = [ "rust" "rustc" "cargo" "build" ];
    };
    go = {
      package = pkgs.go;
      name = { en = "Go"; zh-CN = "Go 语言工具链"; };
      description = { en = "Statically typed, compiled language with fast builds and built-in concurrency toolchain."; zh-CN = "编译迅捷、内置并发支持的静态类型编程语言与完整工具链。"; };
      categories = [ "dev" ];
      tags = [ "golang" "language" "compiler" "dev" ];
    };
    clang = {
      package = pkgs.clang;
      name = { en = "Clang C/C++ Compiler"; zh-CN = "Clang C/C++ 编译器"; };
      description = { en = "LLVM C/C++/Objective-C compiler toolchain with fast diagnostics and modern standards support."; zh-CN = "基于 LLVM 的 C/C++ 编译器工具链，诊断清晰且支持现代语言标准。"; };
      categories = [ "dev" ];
      tags = [ "c" "cpp" "llvm" "compiler" ];
    };
    gh = {
      package = pkgs.gh;
      name = { en = "GitHub CLI"; zh-CN = "GitHub CLI (gh)"; };
      description = { en = "Official command-line tool for GitHub pull requests, issues, releases, and Actions."; zh-CN = "GitHub 官方命令行工具，在终端直接管理 PR、Issue、Release 与 Actions。"; };
      categories = [ "dev" ];
      tags = [ "github" "git" "cli" "pr" ];
    };
    inkscape = {
      package = pkgs.inkscape;
      name = { en = "Inkscape"; zh-CN = "Inkscape 矢量绘图"; };
      description = { en = "Professional open-source SVG vector graphics editor for icons, diagrams, and illustrations."; zh-CN = "专业开源 SVG 矢量图形编辑器，适用于图标设计、图表绘制与排版插画。"; };
      categories = [ "creative" ];
      tags = [ "vector" "svg" "design" "graphics" ];
    };
    darktable = {
      package = pkgs.darktable;
      name = { en = "darktable"; zh-CN = "darktable RAW 修图"; };
      description = { en = "Open-source photography workflow app and non-destructive RAW image developer."; zh-CN = "开源摄影工作流与无损 RAW 后期调色暗房软件。"; };
      categories = [ "creative" ];
      tags = [ "raw" "photo" "photography" "color" ];
    };
    audacity = {
      package = pkgs.audacity;
      name = { en = "Audacity"; zh-CN = "Audacity 音频编辑"; };
      description = { en = "Multi-track audio editor and recorder for podcasts, voice cleanup, and sound mixing."; zh-CN = "经典开源多轨音频录制与剪辑软件，适用于播客、降噪与混音。"; };
      categories = [ "creative" ];
      tags = [ "audio" "sound" "recorder" "editor" ];
    };
    mpv = {
      package = pkgs.mpv;
      name = { en = "mpv Media Player"; zh-CN = "mpv 媒体播放器"; };
      description = { en = "High-quality, scriptable command-line and Wayland media player supporting nearly every codec."; zh-CN = "画质出众、支持脚本扩展与原生 Wayland 的全格式媒体播放器。"; };
      categories = [ "creative" ];
      tags = [ "video" "audio" "player" "wayland" ];
    };
    vlc = {
      package = pkgs.vlc;
      name = { en = "VLC Media Player"; zh-CN = "VLC 媒体播放器"; };
      description = { en = "Versatile multimedia player and streamer capable of playing local files and network streams."; zh-CN = "全能多媒体播放器，支持本地音视频文件与网络流媒体播放。"; };
      categories = [ "creative" ];
      tags = [ "video" "audio" "player" "streaming" ];
    };
    musescore = {
      package = pkgs.musescore;
      name = { en = "MuseScore Studio"; zh-CN = "MuseScore 乐谱制作"; };
      description = { en = "Open-source music notation and composition software for creating, playing, and printing sheet music."; zh-CN = "开源专业乐谱制作与作曲软件，支持五线谱编辑、音频试听与乐谱排版导出。"; };
      categories = [ "creative" ];
      tags = [ "music" "notation" "score" "audio" ];
    };
    foot = {
      package = pkgs.foot;
      name = { en = "Foot Terminal"; zh-CN = "Foot 轻量终端"; };
      description = { en = "Ultra-lightweight, fast Wayland-native terminal emulator with low memory usage."; zh-CN = "极速轻量的原生 Wayland 终端模拟器，启动快、内存占用极低。"; };
      categories = [ "tools" ];
      tags = [ "terminal" "wayland" "lightweight" "cli" ];
    };
    fastfetch = {
      package = pkgs.fastfetch;
      name = { en = "fastfetch"; zh-CN = "fastfetch 系统信息"; };
      description = { en = "Fast, customizable CLI system information viewer for OS, kernel, CPU, GPU, and memory."; zh-CN = "高速可定制的命令行系统信息展示工具，一目了然查看系统、CPU、GPU 与内存。"; };
      categories = [ "tools" ];
      tags = [ "sysinfo" "cli" "terminal" "benchmark" ];
    };
    htop = {
      package = pkgs.htop;
      name = { en = "htop"; zh-CN = "htop 进程监控"; };
      description = { en = "Interactive terminal process viewer for monitoring CPU, memory, and running tasks."; zh-CN = "交互式终端进程与资源监控工具，实时查看 CPU、内存与任务状态。"; };
      categories = [ "tools" ];
      tags = [ "monitor" "process" "cli" "system" ];
    };
    dolphin = {
      package = pkgs.kdePackages.dolphin;
      name = { en = "Dolphin File Manager"; zh-CN = "Dolphin 文件管理器"; };
      description = { en = "Feature-rich KDE file manager with tabs, split view, thumbnails, and archive/network browsing."; zh-CN = "功能丰富的 KDE 文件管理器，支持标签页、双栏分屏、缩略图预览与压缩包浏览。"; };
      categories = [ "tools" ];
      tags = [ "files" "file-manager" "kde" "desktop" ];
    };
    p7zip = {
      package = pkgs.p7zip;
      name = { en = "p7zip"; zh-CN = "p7zip 压缩解压"; };
      description = { en = "Command-line archive utility supporting 7z, zip, tar, gzip, and many other formats."; zh-CN = "命令行压缩与解压工具，支持 7z、zip、tar、gzip 等主流归档格式。"; };
      categories = [ "tools" ];
      tags = [ "archive" "zip" "7z" "cli" ];
    };
    curl = {
      package = pkgs.curl;
      name = { en = "curl"; zh-CN = "curl 网络传输"; };
      description = { en = "Command-line tool for transferring data over HTTP, HTTPS, FTP, and testing APIs."; zh-CN = "经典命令行网络数据传输与 API 调试工具，支持 HTTP/HTTPS 等多种协议。"; };
      categories = [ "tools" ];
      tags = [ "network" "http" "download" "cli" ];
    };
    wget = {
      package = pkgs.wget;
      name = { en = "GNU Wget"; zh-CN = "Wget 下载工具"; };
      description = { en = "Reliable non-interactive command-line downloader with resume and recursive mirror support."; zh-CN = "稳定可靠的命令行下载工具，支持断点续传与递归镜像下载。"; };
      categories = [ "tools" ];
      tags = [ "network" "download" "http" "cli" ];
    };
    jq = {
      package = pkgs.jq;
      name = { en = "jq"; zh-CN = "jq JSON 处理"; };
      description = { en = "Lightweight and flexible command-line JSON processor for filtering, formatting, and scripting."; zh-CN = "轻量灵活的命令行 JSON 查询、格式化与转换工具。"; };
      categories = [ "tools" ];
      tags = [ "json" "cli" "scripting" "data" ];
    };
    rclone = {
      package = pkgs.rclone;
      name = { en = "rclone"; zh-CN = "rclone 云端同步"; };
      description = { en = "Command-line sync and mount tool for S3, WebDAV, Google Drive, OneDrive, and 40+ cloud backends."; zh-CN = "强大的命令行云存储同步工具，支持 WebDAV、S3 及数十种网盘协议。"; };
      categories = [ "tools" ];
      tags = [ "sync" "cloud" "webdav" "backup" ];
    };
    wl-clipboard = {
      package = pkgs.wl-clipboard;
      name = { en = "wl-clipboard"; zh-CN = "wl-clipboard 剪贴板"; };
      description = { en = "Wayland command-line copy and paste utilities (wl-copy / wl-paste) for terminal workflows."; zh-CN = "Wayland 命令行剪贴板工具（wl-copy / wl-paste），打通终端与系统剪贴板。"; };
      categories = [ "tools" ];
      tags = [ "wayland" "clipboard" "cli" "utility" ];
    };
    vulkan-tools = {
      package = pkgs.vulkan-tools;
      name = { en = "Vulkan Tools"; zh-CN = "Vulkan 工具集"; };
      description = { en = "Official Khronos Vulkan diagnostic utilities including vulkaninfo and vkcube."; zh-CN = "Khronos 官方 Vulkan 诊断工具集，包含 vulkaninfo 与 vkcube 测试程序。"; };
      categories = [ "tools" ];
      tags = [ "vulkan" "gpu" "diagnostics" "vkcube" ];
    };
    vkmark = {
      package = pkgs.vkmark;
      name = { en = "vkmark"; zh-CN = "vkmark Vulkan 基准"; };
      description = { en = "Extensible Vulkan GPU benchmark suite with native Wayland winsys support."; zh-CN = "可扩展的 Vulkan GPU 性能基准测试套件，原生支持 Wayland 窗口系统。"; };
      categories = [ "tools" ];
      tags = [ "vulkan" "gpu" "benchmark" "wayland" ];
    };
    glmark2 = {
      package = pkgs.glmark2;
      name = { en = "glmark2"; zh-CN = "glmark2 OpenGL 基准"; };
      description = { en = "OpenGL and OpenGL ES 2.0 GPU benchmark suite for verifying Zink and Mesa rendering performance."; zh-CN = "OpenGL / OpenGL ES 2.0 GPU 基准测试工具，用于检验 Zink 与 Mesa 渲染性能。"; };
      categories = [ "tools" ];
      tags = [ "opengl" "gpu" "benchmark" "zink" ];
    };
    preset-starter = {
      package = packages.preset-starter;
      name = { en = "Starter Desktop Preset"; zh-CN = "桌面入门套件预设"; };
      description = { en = "Lightweight all-FOSS beginner bundle: Niri Desktop, Kitty, PDF Arranger, GNOME Text Editor, zenity native Linux file dialogs, fastfetch, htop, vulkan-tools, and Oronix Doctor."; zh-CN = "轻量全开源入门套件包：Niri 桌面、Kitty、PDF Arranger、GNOME 文本编辑器、zenity 原生 Linux 文件对话框、fastfetch、htop、vulkan-tools 与 Oronix 系统体检。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "starter" "desktop" "niri" "bundle" "oronix" ];
    };
    preset-niri = {
      package = packages.preset-niri;
      name = { en = "Niri Desktop Preset"; zh-CN = "Niri 卷轴桌面预设"; };
      description = { en = "Minimal horizontal scrolling desktop bundle: Niri Desktop (oronix-wm-niri), Foot Wayland terminal, zenity native file dialogs, and wl-clipboard."; zh-CN = "轻量横向卷轴桌面套件包：Niri 桌面（oronix-wm-niri）、Foot 原生 Wayland 终端、zenity 文件对话框与 wl-clipboard。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "desktop" "niri" "wm" "oronix" ];
    };
    preset-gpu-benchmark = {
      package = packages.preset-gpu-benchmark;
      name = { en = "GPU Benchmark Preset"; zh-CN = "GPU 基准测试预设"; };
      description = { en = "All-in-one Vulkan/OpenGL test bundle with vkmark, glmark2, mesa-demos, vulkan-tools, oronix-gpu-info, and Oronix Doctor."; zh-CN = "一站式 Vulkan/OpenGL 测试包：包含 vkmark、glmark2、mesa-demos、vulkan-tools、oronix-gpu-info 与 Oronix 系统体检。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "gpu" "benchmark" "vulkan" ];
    };
    preset-dev = {
      package = packages.preset-dev;
      name = { en = "Dev Workspace Preset"; zh-CN = "开发工作站预设"; };
      description = { en = "Curated coding bundle combining VSCodium, Zed Editor, Git, ripgrep, fd, Foot terminal, and zenity native Linux file dialogs."; zh-CN = "精选开发套件包：VSCodium、Zed 编辑器、Git、ripgrep、fd、Foot 终端与 zenity 原生 Linux 文件对话框。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "dev" "ide" "oronix" ];
    };
    preset-creative = {
      package = packages.preset-creative;
      name = { en = "Creative Suite Preset"; zh-CN = "创意设计套件预设"; };
      description = { en = "3D and digital painting preset bundling Blender, Krita, and Breeze icons."; zh-CN = "3D 与数字绘画预设包，内置 Blender、Krita 与 Breeze 图标集。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "creative" "blender" "krita" ];
    };
    preset-kde = {
      package = packages.preset-kde;
      name = { en = "KDE File Manager Preset"; zh-CN = "KDE 文件管理预设"; };
      description = { en = "Complete Dolphin file manager environment with kdialog native Linux file dialogs, KIO plugins, MIME database, and Breeze icons."; zh-CN = "完整的 Dolphin 文件管理套件，包含 kdialog 原生 Linux 文件对话框、KIO 扩展、MIME 数据库与 Breeze 图标。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "kde" "dolphin" "files" ];
    };
    preset-vulkan-ai = {
      package = packages.preset-vulkan-ai;
      name = { en = "Local Vulkan AI Preset"; zh-CN = "本地 Vulkan AI 预设"; };
      description = { en = "Run local GGUF LLMs with llama.cpp Vulkan, vulkan-tools, curl, and Oronix AI WebUI helpers."; zh-CN = "本地 Vulkan 大模型推理预设，集成 llama.cpp Vulkan、vulkan-tools 与 Oronix AI WebUI 助手。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "ai" "llm" "vulkan" ];
    };
    preset-box64-wine = {
      package = packages.preset-box64-wine;
      name = { en = "Windows Apps Preset (Box64 + Wine)"; zh-CN = "Windows 应用预设 (Box64 + Wine)"; };
      description = { en = "Experimental ARM64 Windows compatibility bundle with Box64, x86_64 Wine WoW64, DXVK, and DejaVu fonts."; zh-CN = "实验性 ARM64 Windows 兼容预设，包含 Box64、x86_64 Wine WoW64、DXVK 与 DejaVu 字体。"; };
      categories = [ "oronix" ];
      tags = [ "preset" "wine" "box64" "windows" "arm64" ];
    };
    box64-wine = {
      package = packages.box64-wine;
      name = { en = "Box64 + Wine + DXVK Runtime"; zh-CN = "Box64 + Wine + DXVK 运行时"; };
      description = { en = "Zero-compile ARM64 Box64 + x86_64 Wine WoW64 (Wayland) + DXVK wrapper suite for Oronix."; zh-CN = "零编译 ARM64 Box64 + x86_64 Wine WoW64（Wayland）与 DXVK 封装运行时。"; };
      categories = [ "oronix" ];
      tags = [ "wine" "box64" "dxvk" "windows" "arm64" ];
    };
    gpu-tools = {
      package = packages.gpu-tools;
      name = { en = "Oronix GPU Tools"; zh-CN = "Oronix GPU 检测工具"; };
      description = { en = "Provides the oronix-gpu-info script for one-command Vulkan and Wayland EGL diagnostics."; zh-CN = "提供 oronix-gpu-info 命令，一键查看 Vulkan 与 Wayland EGL 硬件加速状态。"; };
      categories = [ "oronix" ];
      tags = [ "gpu" "vulkan" "egl" "diagnostics" ];
    };
    ai-tools = {
      package = packages.ai-tools;
      name = { en = "Oronix AI Tools"; zh-CN = "Oronix AI 启动助手"; };
      description = { en = "Provides oronix-ai-devices and oronix-llama-webui helper scripts for local Vulkan LLM inference."; zh-CN = "提供 oronix-ai-devices 与 oronix-llama-webui 助手脚本，便捷启动本地 Vulkan AI 服务。"; };
      categories = [ "oronix" ];
      tags = [ "ai" "llm" "llama.cpp" "vulkan" ];
    };
  };
}
