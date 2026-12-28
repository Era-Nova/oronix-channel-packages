# GPU drivers, in probe order. Each driver lists the GPUs it supports in `match`; a client offers the
# first matching driver that provides a host build for the host side, and likewise for the guest side.
# Versions come from gpu/drivers.json, keyed by `id`.
#
# A match entry holds when all of its fields hold:
#   gpu         "adreno" | "mali"
#   models      Adreno numbers or Mali model names ("g76", "g1-ultra")
#   from, to    an inclusive range of Adreno numbers
#   vendors     lower-case Build.MANUFACTURER values
#   env         variables the guest gets with this driver on that GPU
#   defaultHost false: on that GPU the host build is not offered as the default
let
  maliBifrost = [ "g31" "g51" "g52" "g71" "g72" "g76" ];
  maliValhall = [
    "g57" "g68" "g77" "g78" "g310" "g510" "g610" "g710" "g615" "g620" "g625" "g715" "g720" "g725" "g925"
    "g1-pro" "g1-premium" "g1-ultra"
  ];
  panvkEnv = { PANVK_KBASE_DRI3 = "1"; };
in
[
  {
    id = "panvk-kirin990";
    kind = "panvk";
    name = "PanVK Kirin 990";
    description = {
      en = "Huawei Kirin 990 Mali-G76 (kbase uAPI 11.38, HarmonyOS 4.2 / EMUI)";
      zh-CN = "华为麒麟 990 Mali-G76（kbase uAPI 11.38，HarmonyOS 4.2 / EMUI）";
    };
    match = [
      {
        gpu = "mali";
        models = [ "g76" ];
        vendors = [ "huawei" "honor" ];
        env = panvkEnv;
        defaultHost = false;
      }
    ];
  }
  {
    id = "turnip-8g2-oneui";
    kind = "turnip";
    name = "Turnip 8 Gen 2 One UI";
    description = {
      en = "Snapdragon 8 Gen 2 on Samsung One UI, without the flicker";
      zh-CN = "三星 One UI 上的骁龙 8 Gen 2，修复闪烁";
    };
    match = [
      {
        gpu = "adreno";
        models = [ 740 ];
        vendors = [ "samsung" ];
      }
    ];
  }
  {
    id = "turnip-a8xx";
    kind = "turnip";
    name = "Turnip A8xx";
    description = {
      en = "Adreno 8xx (Snapdragon 8 Elite)";
      zh-CN = "Adreno 8xx（骁龙 8 至尊版）";
    };
    match = [ { gpu = "adreno"; from = 800; to = 999; } ];
  }
  {
    id = "turnip-710-720";
    kind = "turnip";
    name = "Turnip A710 / A720";
    description = {
      en = "Adreno 710 / 720 / 722";
      zh-CN = "Adreno 710 / 720 / 722";
    };
    match = [ { gpu = "adreno"; models = [ 710 720 722 ]; } ];
  }
  {
    id = "turnip-standard";
    kind = "turnip";
    name = "Turnip";
    description = {
      en = "Adreno 6xx / 7xx (Snapdragon 8 Gen 3 and earlier)";
      zh-CN = "Adreno 6xx / 7xx（骁龙 8 Gen 3 及更早）";
    };
    match = [ { gpu = "adreno"; from = 600; to = 799; } ];
  }
  {
    id = "panvk-universal";
    kind = "panvk";
    name = "PanVK";
    description = {
      en = "ARM Mali / Immortalis Bifrost and Valhall (Dimensity, XRing O1, Tensor G1–G4, Exynos)";
      zh-CN = "ARM Mali / Immortalis Bifrost 与 Valhall（天玑、玄戒 O1、Tensor G1–G4、Exynos）";
    };
    match = [
      {
        gpu = "mali";
        models = maliBifrost ++ maliValhall;
        env = panvkEnv;
        defaultHost = false;
      }
    ];
  }
  {
    id = "turnip-banners-aio";
    kind = "turnip";
    name = "Turnip All-in-One";
    description = {
      en = "The412Banner all-in-one Adreno build";
      zh-CN = "The412Banner 全系 Adreno 构建";
    };
    match = [ { gpu = "adreno"; from = 600; to = 999; } ];
  }
  {
    id = "turnip-lfdevs";
    kind = "turnip";
    name = "Turnip lfdevs";
    description = {
      en = "lfdevs Linux builds for Adreno 6xx–8xx";
      zh-CN = "lfdevs 的 Linux 构建，Adreno 6xx–8xx";
    };
    match = [ { gpu = "adreno"; from = 600; to = 899; } ];
  }
  {
    id = "turnip-peanuts";
    kind = "turnip";
    name = "Turnip Peanuts";
    description = {
      en = "Alliance-Sky Peanuts Native for Adreno 6xx / 7xx";
      zh-CN = "Alliance-Sky Peanuts Native，Adreno 6xx / 7xx";
    };
    match = [ { gpu = "adreno"; from = 600; to = 799; } ];
  }
  {
    id = "turnip-peanuts-a8xx";
    kind = "turnip";
    name = "Turnip Peanuts A8xx";
    description = {
      en = "Alliance-Sky Peanuts Native for Adreno 8xx";
      zh-CN = "Alliance-Sky Peanuts Native，Adreno 8xx";
    };
    match = [ { gpu = "adreno"; from = 800; to = 999; } ];
  }
  {
    id = "turnip-stevenmxz";
    kind = "turnip";
    name = "Turnip StevenMXZ";
    description = {
      en = "StevenMXZ Mesa Turnip for Adreno 6xx / 7xx";
      zh-CN = "StevenMXZ 的 Mesa Turnip，Adreno 6xx / 7xx";
    };
    match = [ { gpu = "adreno"; from = 600; to = 799; } ];
  }
  {
    id = "turnip-stevenmxz-oneui";
    kind = "turnip";
    name = "Turnip StevenMXZ One UI";
    description = {
      en = "StevenMXZ Mesa Turnip for Samsung One UI on Snapdragon 8 Gen 2";
      zh-CN = "StevenMXZ 的 Mesa Turnip，三星 One UI 骁龙 8 Gen 2";
    };
    match = [
      {
        gpu = "adreno";
        models = [ 740 ];
        vendors = [ "samsung" ];
      }
    ];
  }
  {
    id = "turnip-stevenmxz-gen8";
    kind = "turnip";
    name = "Turnip StevenMXZ Gen8";
    description = {
      en = "StevenMXZ Mesa Turnip for Adreno 8xx";
      zh-CN = "StevenMXZ 的 Mesa Turnip，Adreno 8xx";
    };
    match = [ { gpu = "adreno"; from = 800; to = 999; } ];
  }
  {
    id = "panvk-fristonerr";
    kind = "panvk";
    name = "PanVK FristOneRR";
    description = {
      en = "FristOneRR PanVK for Mali Bifrost / Valhall";
      zh-CN = "FristOneRR 的 PanVK，Mali Bifrost / Valhall";
    };
    match = [
      {
        gpu = "mali";
        models = maliBifrost ++ maliValhall;
        env = panvkEnv;
        defaultHost = false;
      }
    ];
  }
]
