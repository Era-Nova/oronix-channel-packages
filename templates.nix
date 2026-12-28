# Instance templates. The attribute name is the template id; packages lists attributes of the channel's packages.
{
  starter-desktop = {
    base = "desktop";
    name = { en = "Starter Desktop"; zh-CN = "桌面入门套件"; };
    description = { en = "Lightweight all-FOSS starter bundle with Niri Desktop (oronix-wm-niri), Kitty GPU terminal, PDF Arranger, GNOME Text Editor, zenity native Linux file dialogs, htop/fastfetch, Oronix Doctor diagnostics, and a one-tap vkcube Vulkan test."; zh-CN = "轻量全开源入门套件，预装 Niri 桌面（oronix-wm-niri）、Kitty GPU 终端、PDF Arranger、GNOME 文本编辑器、zenity 原生 Linux 文件对话框、htop/fastfetch、Oronix 系统体检与一键 vkcube Vulkan 3D 测试。"; };
    instanceName = "Starter";
    packages = [ "kitty" "fastfetch" "htop" "pdfarranger" "gnome-text-editor" "zenity" "vulkan-tools" "doctor" "wm-niri" ];
    instance = { zink = true; };
    launchers = {
      starter-info = { name = "System Info (fastfetch)"; exec = "fastfetch --logo-type small"; terminal = true; };
      starter-htop = { name = "System Monitor (htop)"; exec = "htop"; terminal = true; };
      starter-vkcube = { name = "3D GPU Test (vkcube)"; exec = "vkcube --wsi wayland"; terminal = false; };
    };
  };
  niri-desktop = {
    base = "desktop";
    name = { en = "Niri Desktop Workbench"; zh-CN = "Niri 卷轴桌面工作台"; };
    description = { en = "Minimal horizontal scrolling Linux desktop workbench with Niri Desktop (oronix-wm-niri), Foot Wayland terminal, zenity native Linux file dialogs, wl-clipboard, and Zink GPU acceleration."; zh-CN = "轻量横向卷轴 Linux 桌面工作台，预装 Niri 桌面（oronix-wm-niri）、Foot 原生 Wayland 终端、zenity 文件对话框与 wl-clipboard，默认开启 Zink GPU 加速。"; };
    instanceName = "Niri Desktop";
    packages = [ "wm-niri" "foot" "zenity" "wl-clipboard" ];
    instance = { zink = true; };
  };
  kde-desktop = {
    base = "desktop";
    name = { en = "KDE File Manager Suite"; zh-CN = "KDE 文件管理完整套件"; };
    description = { en = "Pre-installs Dolphin file manager, kdialog native Linux file dialogs, default MIME associations, thumbnails/KIO plugins, and Breeze icons out of the box."; zh-CN = "预装 Dolphin 文件管理器、kdialog 原生 Linux 文件对话框及默认应用关联、MIME 数据库、缩略图/协议扩展与 Breeze 图标，开箱即用。"; };
    instanceName = "KDE Desktop";
    packages = [ "dolphin" "kdialog" "kde-cli-tools" "shared-mime-info" "kio-extras" "breeze-icons" ];
  };
  gpu-benchmark = {
    base = "desktop";
    name = { en = "GPU Benchmark Demo"; zh-CN = "GPU 性能基准演示"; };
    description = { en = "Pre-installs vkmark, glmark2, mesa-demos, vulkan-tools, and Oronix Doctor with Zink enabled plus one-tap Vulkan/EGL info and 1080p benchmark launchers."; zh-CN = "预装 vkmark、glmark2、mesa-demos、vulkan-tools 与 Oronix 系统体检，默认开启 Zink 并附带 Vulkan/EGL 检测与 1080p 基准测试一键入口。"; };
    instanceName = "GPU Demo";
    packages = [ "vkmark" "glmark2" "mesa-demos" "vulkan-tools" "gpu-tools" "doctor" ];
    instance = { zink = true; };
    launchers = {
      gpu-info = { name = "Vulkan & EGL Info"; exec = "oronix-gpu-info"; terminal = true; };
      gpu-vkmark = { name = "vkmark (Vulkan 1080p)"; exec = "vkmark --winsys wayland --size 1920x1080"; terminal = true; };
      gpu-glmark2 = { name = "glmark2 (OpenGL 1080p)"; exec = "glmark2-wayland --size 1920x1080"; terminal = true; };
      gpu-vkcube = { name = "vkcube (Wayland)"; exec = "vkcube --wsi wayland"; terminal = false; };
    };
  };
  creative-suite = {
    base = "desktop";
    name = { en = "Blender + Krita Creative Suite"; zh-CN = "Blender + Krita 创意套件"; };
    description = { en = "Pre-installs Blender, Krita, and Breeze icons with Zink acceleration and landscape + manual-IME presets for pen and touch workflows."; zh-CN = "预装 Blender、Krita 与 Breeze 图标，默认开启 Zink 加速并为触控/手写笔预设横屏与禁用自动弹键盘。"; };
    instanceName = "Creative";
    packages = [ "blender" "krita" "breeze-icons" ];
    instance = { zink = true; };
    apps = {
      "blender.desktop" = { orientation = "landscape"; disableAutoIme = true; };
      "org.kde.krita.desktop" = { orientation = "landscape"; disableAutoIme = true; };
    };
  };
  dev-workspace = {
    base = "desktop";
    name = { en = "VSCodium + Zed Dev Workspace"; zh-CN = "VSCodium + Zed 开发工作站"; };
    description = { en = "Pre-installs VSCodium, Zed Editor, Git, ripgrep, fd, foot terminal, and zenity native Linux file dialogs with unprivileged dev user, Zink, and browser/Electron sandbox compatibility."; zh-CN = "预装 VSCodium、Zed 编辑器、Git、ripgrep、fd、foot 终端与 zenity 原生 Linux 文件对话框，预设普通用户 dev、Zink 加速与浏览器/Electron 沙盒兼容。"; };
    instanceName = "Dev";
    packages = [ "vscodium" "zed-editor" "git" "ripgrep" "fd" "foot" "zenity" ];
    instance = { fakeRoot = false; username = "dev"; zink = true; compatSandbox = true; };
  };
  local-vulkan-ai = {
    base = "desktop";
    name = { en = "Local Vulkan AI"; zh-CN = "本地 Vulkan AI"; };
    description = { en = "Pre-installs llama.cpp (Vulkan), vulkan-tools, and curl with Zink enabled plus one-tap Vulkan AI device inspector and Llama.cpp WebUI launchers."; zh-CN = "预装 llama.cpp (Vulkan)、vulkan-tools 与 curl，默认开启 Zink 并附带一键 Vulkan AI 设备检测与 Llama.cpp WebUI 启动入口。"; };
    instanceName = "Vulkan AI";
    packages = [ "llama-cpp-vulkan" "vulkan-tools" "curl" "ai-tools" ];
    instance = { zink = true; };
    launchers = {
      ai-devices = { name = "Vulkan AI Devices"; exec = "oronix-ai-devices"; terminal = true; };
      ai-webui = { name = "Llama.cpp WebUI"; exec = "oronix-llama-webui"; terminal = true; };
    };
  };
  box64-wine = {
    base = "desktop";
    name = { en = "Windows Apps (Box64 + Wine · Experimental)"; zh-CN = "Windows 应用 (Box64 + Wine · 实验性)"; };
    description = { en = "Experimental ARM64 preset. Installs Box64 0.4.4, x86_64 Wine 11.0 WoW64 (winewayland.drv), DXVK 3.1.1 (64-bit & 32-bit), and DejaVu fonts with an unprivileged wine user, Zink/Turnip acceleration, and .exe / winecfg / Explorer / DXVK tools."; zh-CN = "实验性 ARM64 预设。预装 Box64 0.4.4、x86_64 Wine 11.0 WoW64（winewayland.drv）、DXVK 3.1.1（64 位与 32 位）与 DejaVu 字体，预设普通用户 wine、Zink/Turnip 加速及 .exe 启动、Wine 设置、文件管理与 DXVK 工具。"; };
    instanceName = "Windows (Box64)";
    packages = [ "box64-wine" "dejavu-fonts" ];
    instance = { fakeRoot = false; username = "wine"; zink = true; compatSandbox = true; };
    launchers = {
      wine-run = { name = "Run Windows .exe"; exec = "oronix-wine-run"; terminal = true; };
      wine-cfg = { name = "Wine Configuration"; exec = "oronix-wine winecfg"; terminal = false; };
      wine-explorer = { name = "Wine File Explorer"; exec = "oronix-wine winefile"; terminal = false; orientation = "landscape"; disableAutoIme = true; };
      wine-dxvk = { name = "Wine / DXVK Status & Setup"; exec = "oronix-wine-dxvk"; terminal = true; };
    };
  };
  cli-workspace = {
    base = "cli";
    name = { en = "CLI Workspace"; zh-CN = "轻量命令行工作区"; };
    description = { en = "Lightweight headless CLI environment built on the minimal cli base profile (no Xwayland, fonts, or desktop overhead) with Git, ripgrep, fd, htop, fastfetch, curl, tmux, and Vim."; zh-CN = "基于极简 cli 基础配置的轻量无桌面命令行环境（不含 Xwayland、字体与桌面开销），预装 Git、ripgrep、fd、htop、fastfetch、curl、tmux 与 Vim。"; };
    instanceName = "CLI";
    packages = [ "git" "ripgrep" "fd" "htop" "fastfetch" "curl" "tmux" "vim" ];
    launchers = {
      cli-info = { name = "System Info (fastfetch)"; exec = "fastfetch --logo-type small"; terminal = true; };
      cli-htop = { name = "System Monitor (htop)"; exec = "htop"; terminal = true; };
    };
  };
}
