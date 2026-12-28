# Where clients download from. The APK carries the copy this file builds at release time, because the seed and
# the first channel pointer are fetched before Nix exists; afterwards clients read the channel's copy.
{
  # Nix binary cache mirrors. `store` is the substituter, `channels` serves `<channel>/git-revision`, and `backup`
  # names the mirror tried after this one.
  nix = {
    official = {
      name = "Official (cache.nixos.org)";
      store = "https://cache.nixos.org";
      channels = "https://channels.nixos.org";
      region = "global";
    };
    nju = {
      name = "南京大学 (NJU)";
      store = "https://mirrors.nju.edu.cn/nix-channels/store";
      channels = "https://mirrors.nju.edu.cn/nix-channels";
      region = "cn";
      backup = "tuna";
    };
    cernet = {
      name = "校园网联合镜像站 (CERNET)";
      store = "https://mirrors.cernet.edu.cn/nix-channels/store";
      channels = "https://mirrors.cernet.edu.cn/nix-channels";
      region = "cn";
      backup = "tuna";
    };
    tuna = {
      name = "清华大学 (TUNA)";
      store = "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store";
      channels = "https://mirrors.tuna.tsinghua.edu.cn/nix-channels";
      region = "cn";
      backup = "nju";
    };
    bfsu = {
      name = "北京外国语大学 (BFSU)";
      store = "https://mirrors.bfsu.edu.cn/nix-channels/store";
      channels = "https://mirrors.bfsu.edu.cn/nix-channels";
      region = "cn";
      backup = "nju";
    };
    ustc = {
      name = "中国科学技术大学 (USTC)";
      store = "https://mirrors.ustc.edu.cn/nix-channels/store";
      channels = "https://mirrors.ustc.edu.cn/nix-channels";
      region = "cn";
      backup = "tuna";
    };
  };

  # GitHub download accelerators. In the GitHub `auto` mode without a proxy, clients whose app language is Chinese or
  # whose Nix mirror is in China try them in order before github.com itself.
  github = [
    "https://hk.gh-proxy.org"
    "https://gh-proxy.com"
  ];

  # The mirror a fresh install starts on, by app language; `*` covers every other language.
  defaults = {
    zh = "tuna";
    "*" = "official";
  };
}
