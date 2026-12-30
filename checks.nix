{ pkgs, lib, released }:

let
  ps = released.packages;
in
{
  wm-niri-check =
    pkgs.runCommand "oronix-wm-niri-check" { } ''
      set -euo pipefail
      test -x "${ps.wm-niri}/bin/oronix-wm-niri"

      desktop="${ps.wm-niri}/share/applications/oronix-wm-niri.desktop"
      test -f "$desktop"
      grep -qx 'Type=Application' "$desktop"
      grep -qx 'Exec=oronix-wm-niri' "$desktop"
      grep -qx 'Icon=oronix-wm-niri' "$desktop"
      grep -qx 'Terminal=false' "$desktop"
      grep -qx 'X-Oronix-Desktop-WM=true' "$desktop"

      svg="${ps.wm-niri}/share/icons/hicolor/scalable/apps/oronix-wm-niri.svg"
      test -f "$svg"
      grep -q '<svg' "$svg"

      touch "$out"
    '';
  doctor-check =
    pkgs.runCommand "oronix-doctor-check" { } ''
      set -euo pipefail
      test -x "${ps.doctor}/bin/oronix-doctor"
      sh -n "${ps.doctor}/bin/oronix-doctor"
      libvk="$(sed -n 's/^export ORONIX_DOCTOR_LIBVULKAN="\(.*\)"$/\1/p' "${ps.doctor}/bin/oronix-doctor")"
      libegl="$(sed -n 's/^export ORONIX_DOCTOR_LIBEGL="\(.*\)"$/\1/p' "${ps.doctor}/bin/oronix-doctor")"
      test -n "$libvk" && test -f "$libvk"
      test -n "$libegl" && test -f "$libegl"

      desktop="${ps.doctor}/share/applications/oronix-doctor.desktop"
      test -f "$desktop"
      grep -qx 'Type=Application' "$desktop"
      grep -qx 'Exec=oronix-doctor' "$desktop"
      grep -qx 'Icon=oronix-doctor' "$desktop"
      grep -qx 'Terminal=true' "$desktop"

      svg="${ps.doctor}/share/icons/hicolor/scalable/apps/oronix-doctor.svg"
      test -f "$svg"
      grep -q '<svg' "$svg"

      if find "${ps.doctor}/share/oronix-doctor" \( -name '__pycache__' -o -name '*.pyc' \) | grep -q .; then
        echo "ERROR: __pycache__ or .pyc leaked into ${ps.doctor}/share/oronix-doctor" >&2
        exit 1
      fi

      work="$TMPDIR/doctor-test"
      mkdir -p "$work/pkgs/doctor" "$work/tests" "$TMPDIR/home" "$TMPDIR/run"
      ln -s "${ps.doctor}/share/oronix-doctor" "$work/pkgs/doctor/src"
      cp "${./tests/test_doctor_probes.py}" "$work/tests/test_doctor_probes.py"
      cp "${./tests/test_doctor_server.py}" "$work/tests/test_doctor_server.py"

      export HOME="$TMPDIR/home"
      export XDG_RUNTIME_DIR="$TMPDIR/run"
      export PYTHONPATH="${ps.doctor}/share/oronix-doctor"
      ${pkgs.python3}/bin/python3 -m unittest discover -s "$work/tests" -p 'test_doctor_*.py' -v

      touch "$out"
    '';
  shell-syntax =
    pkgs.runCommand "oronix-shell-syntax-check" { } ''
      for bin in "${ps.doctor}/bin/"* "${ps.gpu-tools}/bin/"* "${ps.ai-tools}/bin/"*; do
        echo "Checking $bin"
        sh -n "$bin"
      done
      test -x "${ps.gpu-tools}/bin/oronix-gpu-smoke"
      sh -n "${ps.gpu-tools}/bin/oronix-gpu-smoke"
      for bin in \
        "${ps.box64-wine}/bin/box64" \
        "${ps.box64-wine}/bin/oronix-box64" \
        "${ps.box64-wine}/bin/oronix-wine" \
        "${ps.box64-wine}/bin/oronix-dxvk-setup" \
        "${ps.box64-wine}/bin/oronix-wine-run" \
        "${ps.box64-wine}/bin/oronix-wine-dxvk" \
        "${ps.box64-wine}/bin/wineserver" \
        "${ps.steam-arm64}/bin/oronix-steam-arm64" \
        "${ps.steam-arm64}/bin/oronix-steamcmd-arm64" \
        "${ps.steam-arm64}/bin/oronix-gpu-run"; do
        echo "Checking $bin"
        sh -n "$bin"
      done
      touch "$out"
    '';

  box64-wrapper = pkgs.runCommand "oronix-box64-wrapper-check" { } ''
    set -euo pipefail
    bin="${ps.box64-wine}/bin"
    wrapper="$(readlink -f "$bin/oronix-box64")"
    wrap_bin="$(dirname "$wrapper")"
    test "$(readlink -f "$bin/box64")" = "$wrapper"
    test "$(basename "$wrap_bin")" = bin
    test "$(readlink "$wrap_bin/box64")" = oronix-box64
    test "$(ls -A "$wrap_bin")" = $'box64\noronix-box64'
    grep -Fxq "WRAP_BIN=\"$wrap_bin\"" "$wrapper"
    if grep -En 'ORONIX_BINFMT|\$0' "$wrapper"; then exit 1; fi

    # Run the installed wrapper, skipping only the emulator in exec "$BOX64_BIN" "$@".
    echo 'exec() { test "$1" = "$BOX64_BIN"; shift; builtin exec "$@"; }' > "$TMPDIR/probe.bash"
    ln -s "${pkgs.coreutils}/bin/false" "$TMPDIR/box64"
    for path in "" "${pkgs.coreutils}/bin" "$TMPDIR:$wrap_bin"; do
      expected="$wrap_bin''${path:+:$path}:${lib.getBin pkgs.util-linux}/bin"
      actual="$(env -i BASH_ENV="$TMPDIR/probe.bash" PATH="$path" "$bin/box64" ${pkgs.runtimeShell} -eu -c '
        test "$PATH" = "$1"
        test "$(command -v box64)" = "$2/box64"
        box64 ${pkgs.coreutils}/bin/printenv PATH
      ' sh "$expected" "$wrap_bin")"
      test "$actual" = "$expected"
    done

    check_icd() {
      local expected="$1"
      shift
      env -i PATH="$PATH" "$@" "$bin/oronix-dxvk-setup" status "$TMPDIR/status" |
        grep -Fx "Vulkan ICD: $expected"
    }
    check_icd /hw.json VK_ICD_FILENAMES=/hw.json
    check_icd '(not set)' VK_DRIVER_FILES= VK_ICD_FILENAMES=/hw.json
    check_icd /turnip.json VK_DRIVER_FILES=/turnip.json VK_ICD_FILENAMES=/old.json

    # Stub only Box64 calls. Save the regedit input before oronix-wine removes it.
    cat > "$TMPDIR/wine-probe.bash" <<'EOF'
    [[ $0 == */oronix-box64 ]] || return 0
    set -eu
    [[ $2 == --version ]] && exit 0
    test ! -f "$WINEPREFIX/.oronix-initialized"
    case "$2" in
      wineboot) mkdir -p "$WINEPREFIX/drive_c/windows/system32" ;;
      regedit) cp "$WINEPREFIX/drive_c/windows/temp/''${4##*\\}" "$WINEPREFIX/init.reg" ;;
      -w) ;;
      *) exit 1 ;;
    esac
    exit 0
    EOF
    run_wine() {
      env -i PATH="$PATH" HOME="$TMPDIR" BASH_ENV="$TMPDIR/wine-probe.bash" \
        "$@" "$bin/oronix-wine" --version
    }
    check_bootstrap() {
      local prefix="$TMPDIR/$1" expected="$2"
      echo "Checking $1 prefix ($expected DXVK)"
      shift 2
      run_wine WINEPREFIX="$prefix" "$@"
      test -f "$prefix/.oronix-initialized"
      grep -Fxq '"Graphics"="wayland"' "$prefix/init.reg"
      if [ "$expected" = install ]; then
        "$bin/oronix-dxvk-setup" status "$prefix" | grep -F 'DLLs: 64-bit 5/5, 32-bit 5/5'
        grep -Fxq '[HKEY_CURRENT_USER\Software\Wine\DllOverrides]' "$prefix/init.reg"
        for dll in d3d8 d3d9 d3d10core d3d11 dxgi; do
          grep -Fxq "\"$dll\"=\"native,builtin\"" "$prefix/init.reg"
        done
      else
        test -z "$(find "$prefix/drive_c" -name '*.dll' -print -quit)"
        if grep -F 'DllOverrides' "$prefix/init.reg"; then exit 1; fi
      fi
    }
    check_bootstrap empty skip VK_DRIVER_FILES= VK_ICD_FILENAMES=/hw.json
    check_bootstrap legacy install VK_ICD_FILENAMES=/hw.json
    check_bootstrap software install VK_DRIVER_FILES=/lvp.json
    check_bootstrap disabled skip VK_DRIVER_FILES=/hw.json ORONIX_WINE_DXVK=0

    echo "Checking initialized prefix after changing the ICD"
    echo keep > "$TMPDIR/empty/drive_c/windows/system32/dxgi.dll"
    run_wine WINEPREFIX="$TMPDIR/empty" VK_DRIVER_FILES=/hw.json
    test -f "$TMPDIR/empty/.oronix-initialized"
    grep -Fxq keep "$TMPDIR/empty/drive_c/windows/system32/dxgi.dll"
    touch "$out"
  '';

  wine-compat =
    let
      wine = (import ./compat.nix).recipes.wine;
      isWine = name: builtins.elem name wine;
    in
    assert lib.all isWine [
      "wine" "wine64" "oronix-wine" "winecfg" "wineboot" "wineconsole"
      "explorer.exe" "regedit" "msiexec" "winefile" "notepad"
    ];
    assert !(lib.any isWine [ "box64" "oronix-box64" ]);
    pkgs.writeText "oronix-wine-compat.json" (builtins.toJSON wine);

  steam-test = pkgs.runCommand "oronix-steam-arm64-test" { } ''
    set -euo pipefail
    work="$TMPDIR/steam-test"
    mkdir -p "$work/pkgs" "$work/tests"
    cp "${./pkgs/steam-arm64.nix}" "$work/pkgs/steam-arm64.nix"
    cp "${./tests/test_steam_arm64.py}" "$work/tests/test_steam_arm64.py"
    ${pkgs.python3}/bin/python3 -m unittest discover -s "$work/tests" -p 'test_steam_arm64.py' -v
    touch "$out"
  '';
  core-check =
    let
      core = released.core;
      bases = released.bases;
    in
    pkgs.runCommand "oronix-core-check" { } ''
      set -euo pipefail
      for tool in nix nix-store bash env timeout readlink mkdir ln sed grep git ssh brotli ldd; do
        test -x "${core}/bin/$tool" || { echo "core lacks bin/$tool" >&2; exit 1; }
      done
      test -r "${core}/etc/ssl/certs/ca-bundle.crt"
      # Bases reuse the core store paths, so installing a base after core adds nothing twice.
      for rt in "${bases.cli.runtime}" "${bases.desktop.runtime}"; do
        for tool in nix bash git; do
          [ "$(readlink -f "${core}/bin/$tool")" = "$(readlink -f "$rt/bin/$tool")" ] \
            || { echo "$rt/bin/$tool differs from core" >&2; exit 1; }
        done
      done
      touch "$out"
    '';
  bases-check =
    let
      desk = released.bases.desktop;
      cli = released.bases.cli;
      deskRt = desk.runtime;
      deskCfg = desk.config;
      deskFonts = desk.fonts-conf;
      cliCfg = cli.config;
      cliRt = cli.runtime;
      _assertNames =
        assert desk.runtime.name == "oronix-runtime-desktop";
        assert deskCfg.name == "oronix-config-desktop";
        assert deskFonts.name == "oronix-fonts.conf";
        assert desk.opengl-driver.name == "oronix-opengl-driver";
        assert cliRt.name == "oronix-runtime-cli";
        assert cliCfg.name == "oronix-config-cli";
        assert !(cli ? fonts-conf);
        assert !(cli ? opengl-driver);
        true;
    in
    assert _assertNames;
    pkgs.runCommand "oronix-bases-check"
      {
        exportReferencesGraph = [
          "cli-runtime-graph"
          cliRt
        ];
      }
      ''
        set -euo pipefail

        # 1. File layout checks for bases.desktop.config and bases.cli.config
        for f in \
          "${deskCfg}/profile.d/10-oronix-base.sh" \
          "${deskCfg}/profile.d/20-oronix-desktop.sh" \
          "${deskCfg}/profile.d/40-oronix-xdg-init.sh" \
          "${deskCfg}/profile.d/50-oronix-user-dropin.sh" \
          "${deskCfg}/templates/user-dirs.dirs" \
          "${deskCfg}/xdg/menus/applications.menu"; do
          test -f "$f"
        done

        for f in \
          "${cliCfg}/profile.d/10-oronix-base.sh" \
          "${cliCfg}/profile.d/40-oronix-xdg-init.sh" \
          "${cliCfg}/profile.d/50-oronix-user-dropin.sh" \
          "${cliCfg}/templates/user-dirs.dirs"; do
          test -f "$f"
        done
        test ! -e "${cliCfg}/profile.d/20-oronix-desktop.sh"
        test ! -e "${cliCfg}/xdg/menus/applications.menu"
        test ! -e "${cliCfg}/xdg"

        # 2. POSIX sh syntax check on all generated profile.d scripts
        for f in "${deskCfg}/profile.d/"*.sh "${cliCfg}/profile.d/"*.sh; do
          echo "Syntax checking $f"
          sh -n "$f"
        done

        # Ensure default instance-env path is /etc/oronix/instance-env.sh
        grep -q '/etc/oronix/instance-env.sh' "${deskCfg}/profile.d/50-oronix-user-dropin.sh"
        grep -q '/etc/oronix/instance-env.sh' "${cliCfg}/profile.d/50-oronix-user-dropin.sh"

        # 3. XML parse check on fonts-conf and applications.menu
        ${pkgs.python3}/bin/python3 -c 'import sys, xml.etree.ElementTree as ET; ET.parse(sys.argv[1]); ET.parse(sys.argv[2])' \
          "${deskFonts}" "${deskCfg}/xdg/menus/applications.menu"

        # 4. Verify bases.desktop.runtime tools (unzip/patchelf, no legacy auto-patchelf/build hooks)
        #    & bases.cli.runtime stays lean (no python3/desktop)
        test -x "${deskRt}/bin/unzip"
        test -x "${deskRt}/bin/patchelf"
        test -r "${deskRt}/share/nix-ld/lib/libEGL.so.1"
        test -r "${deskRt}/share/nix-ld/lib/libvulkan.so.1"
        test -r "${deskRt}/share/nix-ld/lib/libgbm.so.1"
        test ! -e "${deskRt}/bin/auto-patchelf"
        test ! -e "${deskRt}/share/oronix-build-tools"

        test -x "${cliRt}/bin/bash"
        test -x "${cliRt}/bin/unzip"
        test -x "${cliRt}/bin/patchelf"
        test -r "${cliRt}/share/nix-ld/lib/ld.so"
        test -r "${cliRt}/lib/locale/locale-archive"
        test ! -e "${cliRt}/bin/auto-patchelf"
        test ! -e "${cliRt}/bin/Xwayland"
        test ! -e "${cliRt}/bin/xwayland-satellite"
        if grep -Ei 'xwayland|adwaita-icon-theme|hicolor-icon-theme|gsettings-desktop-schemas|oronix-alsa-pulse|python3|auto-patchelf' cli-runtime-graph; then
          echo "ERROR: bases.cli.runtime closure unexpectedly references desktop or python3/auto-patchelf package!" >&2
          exit 1
        fi

        # 5. Runtime tests for bases.desktop
        desk_home="$TMPDIR/desk-home"
        mkdir -p "$desk_home"
        desk_out="$(
          env -i PATH="$PATH" HOME="$desk_home" ORONIX_CONFIG_DIR="${deskCfg}" ORONIX_RUNTIME_DIR="${cliRt}" \
            sh -eu -c '
              for f in "${deskCfg}/profile.d/"*.sh; do . "$f"; done
              printf "GS=%s|A11Y=%s|AT=%s|SDLJ=%s|SDLH=%s|APP=%s|ALSOFT=%s|JAVA=%s|XDGCFG=%s" \
                "''${GSETTINGS_BACKEND:-}" "''${GTK_A11Y:-}" "''${NO_AT_BRIDGE:-}" \
                "''${SDL_JOYSTICK_DISABLE_UDEV:-}" "''${SDL_HINT_HIDAPI_LIBUSB:-}" \
                "''${APPIMAGE_EXTRACT_AND_RUN:-}" "''${ALSOFT_DRIVERS-UNSET}" \
                "''${_JAVA_AWT_WM_NONREPARENTING-UNSET}" "''${XDG_CONFIG_DIRS:-}"
            '
        )"
        case "$desk_out" in
          "GS=keyfile|A11Y=none|AT=1|SDLJ=1|SDLH=0|APP=1|ALSOFT=UNSET|JAVA=UNSET|XDGCFG="*"${deskCfg}/xdg"*) ;;
          *)
            echo "ERROR: bases.desktop defaults mismatch: [$desk_out]" >&2
            exit 1
            ;;
        esac

        # Conditional PULSE_SERVER/DISPLAY defaults and preserving pre-set non-empty values
        desk_preset_out="$(
          env -i PATH="$PATH" HOME="$desk_home" ORONIX_CONFIG_DIR="${deskCfg}" ORONIX_RUNTIME_DIR="${cliRt}" \
            PULSE_SERVER=unix:/tmp/pulse DISPLAY=:0 GSETTINGS_BACKEND=memory GTK_A11Y=atspi NO_AT_BRIDGE=0 \
            sh -eu -c '
              for f in "${deskCfg}/profile.d/"*.sh; do . "$f"; done
              printf "GS=%s|A11Y=%s|AT=%s|ALSOFT=%s|JAVA=%s" \
                "''${GSETTINGS_BACKEND:-}" "''${GTK_A11Y:-}" "''${NO_AT_BRIDGE:-}" \
                "''${ALSOFT_DRIVERS:-}" "''${_JAVA_AWT_WM_NONREPARENTING:-}"
            '
        )"
        expected_preset="GS=memory|A11Y=atspi|AT=0|ALSOFT=pulse,null|JAVA=1"
        if [ "$desk_preset_out" != "$expected_preset" ]; then
          echo "ERROR: bases.desktop pre-set/conditional mismatch: got [$desk_preset_out], want [$expected_preset]" >&2
          exit 1
        fi

        # Idempotent user-dirs.dirs + directory creation for bases.desktop
        test -f "$desk_home/.config/user-dirs.dirs"
        for d in Desktop Documents Downloads Music Pictures Public Templates Videos; do
          test -d "$desk_home/$d"
        done
        printf '# desktop user edit\n' > "$desk_home/.config/user-dirs.dirs"
        env -i PATH="$PATH" HOME="$desk_home" ORONIX_CONFIG_DIR="${deskCfg}" \
          sh -eu -c '. "${deskCfg}/profile.d/40-oronix-xdg-init.sh"'
        grep -qx '# desktop user edit' "$desk_home/.config/user-dirs.dirs"

        # Override precedence: desktop defaults < instance-env.sh < ~/.config/oronix/profile.sh
        inst_env="$TMPDIR/instance-env.sh"
        cat > "$inst_env" <<'INST'
        export GSETTINGS_BACKEND=dconf
        unset GTK_A11Y
        export ORONIX_LAYER_SHARED=from-instance
        export ORONIX_LAYER_INST=only-instance
        INST
        mkdir -p "$desk_home/.config/oronix"
        cat > "$desk_home/.config/oronix/profile.sh" <<'USR'
        export ORONIX_LAYER_SHARED=from-user
        export ORONIX_LAYER_USER=only-user
        USR
        desk_override_out="$(
          env -i PATH="$PATH" HOME="$desk_home" ORONIX_CONFIG_DIR="${deskCfg}" \
            ORONIX_RUNTIME_DIR="${cliRt}" ORONIX_INSTANCE_ENV_FILE="$inst_env" \
            sh -eu -c '
              for f in "${deskCfg}/profile.d/"*.sh; do . "$f"; done
              printf "GS=%s|A11Y=%s|AT=%s|SHARED=%s|INST=%s|USER=%s" \
                "''${GSETTINGS_BACKEND:-}" "''${GTK_A11Y-UNSET}" "''${NO_AT_BRIDGE:-}" \
                "''${ORONIX_LAYER_SHARED:-}" "''${ORONIX_LAYER_INST:-}" "''${ORONIX_LAYER_USER:-}"
            '
        )"
        expected_override="GS=dconf|A11Y=UNSET|AT=1|SHARED=from-user|INST=only-instance|USER=only-user"
        if [ "$desk_override_out" != "$expected_override" ]; then
          echo "ERROR: bases.desktop override mismatch: got [$desk_override_out], want [$expected_override]" >&2
          exit 1
        fi

        # 6. Runtime tests for bases.cli
        cli_home="$TMPDIR/cli-home"
        mkdir -p "$cli_home"
        cli_base_out="$(
          env -i PATH="$PATH" HOME="$cli_home" ORONIX_CONFIG_DIR="${cliCfg}" ORONIX_RUNTIME_DIR="${cliRt}" \
            sh -eu -c '
              for f in "${cliCfg}/profile.d/"*.sh; do . "$f"; done
              printf "GS=%s|A11Y=%s|AT=%s|NIXLD=%s|NIXLDLIB=%s|LOC=%s|SH=%s|PATH=%s" \
                "''${GSETTINGS_BACKEND-UNSET}" "''${GTK_A11Y-UNSET}" "''${NO_AT_BRIDGE-UNSET}" \
                "''${NIX_LD:-}" "''${NIX_LD_LIBRARY_PATH:-}" "''${LOCALE_ARCHIVE:-}" \
                "''${SHELL:-}" "''${PATH:-}"
            '
        )"
        case "$cli_base_out" in
          "GS=UNSET|A11Y=UNSET|AT=UNSET|NIXLD=${cliRt}/share/nix-ld/lib/ld.so|NIXLDLIB=${cliRt}/share/nix-ld/lib|LOC=${cliRt}/lib/locale/locale-archive|SH=${cliRt}/bin/bash|PATH="*"${cliRt}/bin"*) ;;
          *)
            echo "ERROR: bases.cli base env mismatch: [$cli_base_out]" >&2
            exit 1
            ;;
        esac

        # Idempotent user-dirs.dirs seeding for bases.cli
        test -f "$cli_home/.config/user-dirs.dirs"
        for d in Desktop Documents Downloads Music Pictures Public Templates Videos; do
          test -d "$cli_home/$d"
        done
        printf '# cli user edit\n' > "$cli_home/.config/user-dirs.dirs"
        env -i PATH="$PATH" HOME="$cli_home" ORONIX_CONFIG_DIR="${cliCfg}" \
          sh -eu -c '. "${cliCfg}/profile.d/40-oronix-xdg-init.sh"'
        grep -qx '# cli user edit' "$cli_home/.config/user-dirs.dirs"

        # Drop-in sourcing for bases.cli (instance-env.sh -> ~/.config/oronix/profile.sh)
        mkdir -p "$cli_home/.config/oronix"
        cat > "$cli_home/.config/oronix/profile.sh" <<'CLIUSR'
        export ORONIX_LAYER_SHARED=from-cli-user
        export ORONIX_CLI_DROPIN=loaded
        CLIUSR
        cli_dropin_out="$(
          env -i PATH="$PATH" HOME="$cli_home" ORONIX_CONFIG_DIR="${cliCfg}" \
            ORONIX_RUNTIME_DIR="${cliRt}" ORONIX_INSTANCE_ENV_FILE="$inst_env" \
            sh -eu -c '
              for f in "${cliCfg}/profile.d/"*.sh; do . "$f"; done
              printf "GS=%s|SHARED=%s|INST=%s|CLIUSR=%s" \
                "''${GSETTINGS_BACKEND:-}" "''${ORONIX_LAYER_SHARED:-}" \
                "''${ORONIX_LAYER_INST:-}" "''${ORONIX_CLI_DROPIN:-}"
            '
        )"
        expected_cli_dropin="GS=dconf|SHARED=from-cli-user|INST=only-instance|CLIUSR=loaded"
        if [ "$cli_dropin_out" != "$expected_cli_dropin" ]; then
          echo "ERROR: bases.cli drop-in mismatch: got [$cli_dropin_out], want [$expected_cli_dropin]" >&2
          exit 1
        fi

        # Edge cases: custom XDG_CONFIG_HOME, empty HOME skips user drop-in, directory is not sourced
        custom_xdg="$TMPDIR/custom-xdg"
        mkdir -p "$custom_xdg/oronix" "$TMPDIR/dir-as-env"
        cat > "$custom_xdg/oronix/profile.sh" <<'XDGUSR'
        export ORONIX_CUSTOM_XDG=yes
        XDGUSR
        edge_out="$(
          env -i PATH="$PATH" HOME="$cli_home" XDG_CONFIG_HOME="$custom_xdg" \
            ORONIX_CONFIG_DIR="${cliCfg}" ORONIX_RUNTIME_DIR="${cliRt}" \
            ORONIX_INSTANCE_ENV_FILE="$TMPDIR/dir-as-env" \
            sh -eu -c '
              . "${cliCfg}/profile.d/50-oronix-user-dropin.sh"
              printf "XDG=%s" "''${ORONIX_CUSTOM_XDG:-}"
            '
        )"
        if [ "$edge_out" != "XDG=yes" ]; then
          echo "ERROR: custom XDG_CONFIG_HOME / dir guard mismatch: got [$edge_out]" >&2
          exit 1
        fi
        nohome_out="$(
          env -i PATH="$PATH" HOME="" XDG_CONFIG_HOME="$custom_xdg" \
            ORONIX_CONFIG_DIR="${cliCfg}" ORONIX_RUNTIME_DIR="${cliRt}" \
            sh -eu -c '
              . "${cliCfg}/profile.d/50-oronix-user-dropin.sh"
              printf "XDG=%s" "''${ORONIX_CUSTOM_XDG-UNSET}"
            '
        )"
        if [ "$nohome_out" != "XDG=UNSET" ]; then
          echo "ERROR: empty HOME should skip user drop-in, got [$nohome_out]" >&2
          exit 1
        fi

        touch "$out"
      '';
}
