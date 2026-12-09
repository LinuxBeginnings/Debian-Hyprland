# Hyprland Build Scripts Reference

This document provides a comprehensive technical reference for the Hyprland ecosystem build scripts managed in `Debian-Hyprland` and tracked in `hypr-tags.env`. It describes the purpose of each component, links to upstream repositories, lists Debian and internal Hyprland dependencies, and maps the complete dependency tree.

---

## Dependency Architecture & Hierarchy

The Hyprland ecosystem is layered into four tiers:

1. **Foundational Protocol & Utility Layer (Tier 1)**: Base protocol generators, shared utility primitives, and protocol definitions that require only standard Debian system toolchains.
2. **Intermediate Graphics & Protocol Support Layer (Tier 2)**: Configuration parsers, graphics pipelines, rendering abstraction layers, cursor managers, and wire IPC engines.
3. **Core Compositor & Toolkits (Tier 3)**: Hyprland itself, UI toolkits (`hyprtoolkit`, `hyprtoolkit-lua`), and dialog helpers.
4. **Desktop Utilities, Portals & Daemons (Tier 4)**: End-user applications, lockers, idle daemons, wallpaper managers, authentication agents, and the desktop portal backend.

```
+-------------------------------------------------------------------------------------------------------------+
|                                        Tier 4: Apps, Portals & Daemons                                       |
|  xdph | hyprlock | hypridle | hyprpaper | hyprpicker | hyprpolkitagent | hypriv | hyprsunset | hyprtavern ...   |
+------------------------------------------------------+------------------------------------------------------+
                                                       |
                                                       v
+-------------------------------------------------------------------------------------------------------------+
|                                        Tier 3: Core Compositor & Toolkits                                   |
|                          Hyprland Compositor  <--->  hyprtoolkit  <--->  hyprtoolkit-lua                     |
+------------------------------------------------------+------------------------------------------------------+
                                                       |
                                                       v
+-------------------------------------------------------------------------------------------------------------+
|                                    Tier 2: Graphics, Config & Backends                                      |
|             aquamarine  |  hyprgraphics  |  hyprlang  |  hyprcursor  |  hyprwire  |  hyprwire-protocols        |
+------------------------------------------------------+------------------------------------------------------+
                                                       |
                                                       v
+-------------------------------------------------------------------------------------------------------------+
|                                       Tier 1: Foundations & Generators                                       |
|                  hyprutils  |  hyprwayland-scanner  |  hyprland-protocols  |  wayland-protocols-src            |
+------------------------------------------------------+------------------------------------------------------+
                                                       |
                                                       v
+-------------------------------------------------------------------------------------------------------------+
|                                      Tier 0: Debian System Dependencies                                     |
|             C++23 toolchain (GCC/Clang), CMake, Meson, Wayland, DRM, EGL, Cairo, Pango, Pixman, etc.         |
+-------------------------------------------------------------------------------------------------------------+
```

---

## Dependency Tree

### Text Representation

```text
hyprutils (Foundation)
├── aquamarine
│   └── Hyprland
├── hyprlang
│   ├── hyprcursor
│   │   └── Hyprland
│   ├── hypridle
│   ├── hyprlock
│   ├── hyprpaper
│   ├── hyprpolkitagent
│   ├── hyprsunset
│   └── Hyprland
├── hyprgraphics
│   ├── hyprlock
│   ├── hyprpaper
│   ├── hyprtoolkit
│   │   ├── hyprtoolkit-lua (Lua 5.5 custom decorations)
│   │   │   └── Hyprland (Lua decorations)
│   │   ├── hypriv
│   │   ├── hyprpaper
│   │   ├── hyprpolkitagent
│   │   └── hyprpwcenter
│   └── Hyprland
├── hyprwire
│   ├── hyprwire-protocols
│   │   └── hyprtavern
│   ├── hyprpaper
│   └── Hyprland
├── hyprshutdown
├── hyprsysteminfo
└── hypriv

hyprwayland-scanner (Code Generator)
├── aquamarine
├── hyprgraphics
├── hyprland-protocols
│   ├── Hyprland
│   ├── hyprpaper
│   ├── hyprtavern
│   └── xdph
├── Hyprland
├── hypridle
├── hyprlock
├── hyprpaper
├── hyprpicker
├── hyprpolkitagent
├── hyprsunset
├── hyprtavern
└── xdph

wayland-protocols-src (Base Protocols)
├── aquamarine
├── Hyprland
├── hyprpaper
├── hyprtavern
└── xdph
```

---

## Component Reference

### 1. `hyprutils`
- **Build Script**: `install-scripts/hyprutils.sh`
- **Tag Variable**: `HYPRUTILS_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprutils](https://github.com/hyprwm/hyprutils)
- **Purpose**: Foundational C++ utility library providing shared types, math, strings, memory helpers, and CLI argument parsers for the Hyprland stack.
- **Debian Dependencies**: `cmake`, `pkgconf`, `build-essential`.
- **Hyprland Stack Dependencies**: None (Tier 1 baseline).
- **Dependency Of**: `aquamarine`, `hyprcursor`, `hyprgraphics`, `hypridle`, `hyprland`, `hyprlang`, `hyprlauncher`, `hyprlock`, `hyprpaper`, `hyprpicker`, `hyprpolkitagent`, `hyprpwcenter`, `hyprshutdown`, `hyprsunset`, `hyprsysteminfo`, `hyprtavern`, `hyprtoolkit`, `hyprwire`, `hypriv`, `xdph`.
- **Output Artifacts**: `/usr/local/lib/libhyprutils.so`, `/usr/local/include/hyprutils`, `/usr/local/lib/pkgconfig/hyprutils.pc`.

---

### 2. `hyprwayland-scanner`
- **Build Script**: `install-scripts/hyprwayland-scanner.sh`
- **Tag Variable**: `HYPRWAYLAND_SCANNER_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprwayland-scanner](https://github.com/hyprwm/hyprwayland-scanner)
- **Purpose**: Custom generator tool that produces C++ bindings and server/client glue from Wayland protocol XML files.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libpugixml-dev`, `libwayland-dev`, `libwayland-bin`, `libexpat1-dev`, `libffi-dev`, `wayland-scanner` (>= 1.25.0).
- **Hyprland Stack Dependencies**: None.
- **Dependency Of**: `aquamarine`, `hyprgraphics`, `hypridle`, `hyprland`, `hyprlock`, `hyprpaper`, `hyprpicker`, `hyprpolkitagent`, `hyprsunset`, `hyprtavern`, `xdph`.
- **Output Artifacts**: `/usr/bin/hyprwayland-scanner` (or `/usr/local/bin/hyprwayland-scanner`), `/usr/lib/pkgconfig/hyprwayland-scanner.pc`.

---

### 3. `wayland-protocols-src`
- **Build Script**: `install-scripts/wayland-protocols-src.sh`
- **Tag Variable**: `WAYLAND_PROTOCOLS_TAG`
- **Upstream Repository**: [https://gitlab.freedesktop.org/wayland/wayland-protocols.git](https://gitlab.freedesktop.org/wayland/wayland-protocols.git)
- **Purpose**: Installs latest upstream Wayland XML specifications into `/usr/local/share/wayland-protocols` to ensure modern protocol definitions are available on Debian.
- **Debian Dependencies**: `git`, `libwayland-bin`, `libwayland-dev`, `meson`, `ninja-build`, `pkgconf`.
- **Hyprland Stack Dependencies**: None.
- **Dependency Of**: `aquamarine`, `hyprland`, `hyprpaper`, `hyprtavern`, `xdph`.
- **Output Artifacts**: `/usr/local/share/wayland-protocols`, `/usr/local/share/pkgconfig/wayland-protocols.pc`.

---

### 4. `hyprland-protocols`
- **Build Script**: `install-scripts/hyprland-protocols.sh`
- **Tag Variable**: `HYPRLAND_PROTOCOLS_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprland-protocols](https://github.com/hyprwm/hyprland-protocols)
- **Purpose**: Protocol specifications specifically designed for Hyprland-specific Wayland protocol extensions.
- **Debian Dependencies**: `cmake` or `meson`, `pkgconf`, `git`.
- **Hyprland Stack Dependencies**: None.
- **Dependency Of**: `hyprland`, `hyprpaper`, `hyprtavern`, `xdph`.
- **Output Artifacts**: `/usr/local/share/hyprland-protocols`, `/usr/local/share/pkgconfig/hyprland-protocols.pc`.

---

### 5. `hyprlang`
- **Build Script**: `install-scripts/hyprlang.sh`
- **Tag Variable**: `HYPRLANG_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprlang](https://github.com/hyprwm/hyprlang)
- **Purpose**: Configuration language parser and variable management implementation library for Hyprland and companions.
- **Debian Dependencies**: `cmake`, `pkgconf`, `build-essential`.
- **Hyprland Stack Dependencies**: `hyprutils`.
- **Dependency Of**: `hyprcursor`, `hypridle`, `hyprland`, `hyprlock`, `hyprpaper`, `hyprpolkitagent`, `hyprsunset`, `hyprtoolkit`.
- **Output Artifacts**: `/usr/local/lib/libhyprlang.so`, `/usr/local/include/hyprlang.hpp`, `/usr/local/lib/pkgconfig/hyprlang.pc`.

---

### 6. `hyprcursor`
- **Build Script**: `install-scripts/hyprcursor.sh`
- **Tag Variable**: `HYPRCURSOR_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprcursor](https://github.com/hyprwm/hyprcursor)
- **Purpose**: Cursor engine and parser for modern Wayland cursor themes supporting SVG, animation, and multi-resolution sizing.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libzip-dev`, `librsvg2-dev`, `libcairo2-dev`.
- **Hyprland Stack Dependencies**: `hyprlang`.
- **Dependency Of**: `hyprland`.
- **Output Artifacts**: `/usr/local/lib/libhyprcursor.so`, `/usr/local/include/hyprcursor`, `/usr/local/lib/pkgconfig/hyprcursor.pc`.

---

### 7. `aquamarine`
- **Build Script**: `install-scripts/aquamarine.sh`
- **Tag Variable**: `AQUAMARINE_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/aquamarine](https://github.com/hyprwm/aquamarine)
- **Purpose**: Lightweight Wayland compositor backend library providing DRM, KMS, libinput, Wayland-in-Wayland, and headless rendering backends.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libdrm-dev`, `libgbm-dev`, `libinput-dev`, `libseat-dev`, `libudev-dev`, `libwayland-dev`, `wayland-protocols`.
- **Hyprland Stack Dependencies**: `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: `hyprland`.
- **Output Artifacts**: `/usr/local/lib/libaquamarine.so`, `/usr/local/include/aquamarine`, `/usr/local/lib/pkgconfig/aquamarine.pc`.

---

### 8. `hyprgraphics`
- **Build Script**: `install-scripts/hyprgraphics.sh`
- **Tag Variable**: `HYPRGRAPHICS_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprgraphics](https://github.com/hyprwm/hyprgraphics)
- **Purpose**: Intermediate 2D graphics, color space conversion, font handling, and image decoding (PNG, JPEG, WebP, GIF, JXL).
- **Debian Dependencies**: `cmake`, `pkgconf`, `libcairo2-dev`, `libmagic-dev`, `libjpeg-dev`, `libwebp-dev`, `libgif-dev`, `libspng-dev`, `libjxl-dev`, `libpango1.0-dev`.
- **Hyprland Stack Dependencies**: `hyprutils`.
- **Dependency Of**: `hyprland`, `hyprlock`, `hyprpaper`, `hyprpolkitagent`, `hyprtoolkit`, `hypriv`.
- **Output Artifacts**: `/usr/local/lib/libhyprgraphics.so`, `/usr/local/include/hyprgraphics`, `/usr/local/lib/pkgconfig/hyprgraphics.pc`.

---

### 9. `hyprtoolkit`
- **Build Script**: `install-scripts/hyprtoolkit.sh`
- **Tag Variable**: `HYPRTOOLKIT_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprtoolkit](https://github.com/hyprwm/hyprtoolkit)
- **Purpose**: C++ Wayland GUI widget toolkit providing layouts, buttons, sliders, text inputs, animated surfaces, and system palettes.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libdrm-dev`, `libwayland-dev`, `libxkbcommon-dev`, `libcairo2-dev`, `libpango1.0-dev`.
- **Hyprland Stack Dependencies**: `hyprutils`, `hyprgraphics`.
- **Dependency Of**: `hyprtoolkit-lua`, `hypriv`, `hyprpaper`, `hyprpolkitagent`, `hyprpwcenter`.
- **Output Artifacts**: `/usr/local/lib/libhyprtoolkit.so`, `/usr/local/include/hyprtoolkit`, `/usr/local/lib/pkgconfig/hyprtoolkit.pc`.

---

### 10. `hyprtoolkit-lua`
- **Build Script**: `install-scripts/hyprtoolkit-lua.sh`
- **Tag Variable**: `HYPRTOOLKIT_LUA_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprtoolkit-lua](https://github.com/hyprwm/hyprtoolkit-lua)
- **Purpose**: Lua 5.5 C++ bindings and script runner for Hyprtoolkit, enabling custom window decorations (title bars, controls) in Lua configs.
- **Debian Dependencies**: `cmake`, `pkgconf`, `liblua5.5-dev` (or `liblua5.4-dev`), `lua5.5` (or `lua5.4`), `libdrm-dev`.
- **Hyprland Stack Dependencies**: `hyprtoolkit`, `hyprgraphics`, `hyprutils`.
- **Dependency Of**: Hyprland Lua custom decorations (`require("hyprtoolkit")`).
- **Output Artifacts**: `/usr/local/bin/hyprtoolkit-lua`, `/usr/local/lib/libhyprtoolkit-lua.so`, `/usr/local/lib/lua/5.5/hyprtoolkit.so` (or `/usr/local/lib/lua/5.4/hyprtoolkit.so`), `/usr/local/lib/pkgconfig/hyprtoolkit-lua.pc`.

---

### 11. `hyprwire`
- **Build Script**: `install-scripts/hyprwire.sh`
- **Tag Variable**: `HYPRWIRE_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprwire](https://github.com/hyprwm/hyprwire)
- **Purpose**: High-performance asynchronous IPC protocol library and transport engine based on shared memory and domain sockets.
- **Debian Dependencies**: `cmake`, `pkgconf`, build-essential C++23.
- **Hyprland Stack Dependencies**: `hyprutils`.
- **Dependency Of**: `hyprland` (>= 0.53), `hyprpaper`, `hyprtavern`, `hyprwire-protocols`.
- **Output Artifacts**: `/usr/local/lib/libhyprwire.so`, `/usr/local/include/hyprwire`, `/usr/local/lib/pkgconfig/hyprwire.pc`.

---

### 12. `hyprwire-protocols`
- **Build Script**: `install-scripts/hyprwire-protocols.sh`
- **Tag Variable**: `HYPRWIRE_PROTOCOLS_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprwire-protocols](https://github.com/hyprwm/hyprwire-protocols)
- **Purpose**: Protocol XML bundle used by `hyprwire` code generators for services such as `hyprtavern`.
- **Debian Dependencies**: None (installed XML schemas and pkg-config metadata).
- **Hyprland Stack Dependencies**: `hyprwire`.
- **Dependency Of**: `hyprtavern`.
- **Output Artifacts**: `/usr/local/share/hyprwire-protocols`, `/usr/local/lib/pkgconfig/hyprwire-protocols.pc`.

---

### 13. `hyprland-qt-support`
- **Build Script**: `install-scripts/hyprland-qt-support.sh`
- **Tag Variable**: `HYPRLAND_QT_SUPPORT_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprland-qt-support](https://github.com/hyprwm/hyprland-qt-support)
- **Purpose**: Qt6 QML styles and integration plugins for applications running within Hyprland.
- **Debian Dependencies**: `qt6-base-dev`, `qt6-wayland`, `qt6-declarative-dev`, `qml6-module-qtcore`, `qml6-module-qtquick-layouts`, `qt6-tools-dev`, `qt6-charts-dev`.
- **Hyprland Stack Dependencies**: None.
- **Dependency Of**: Desktop Qt6 styling under Hyprland.
- **Output Artifacts**: `/usr/lib/qt6/plugins`, `/usr/lib/qt6/qml/org/hyprland/style`.

---

### 14. `hyprland-guiutils`
- **Build Script**: `install-scripts/hyprland-guiutils.sh`
- **Tag Variable**: `HYPRLAND_GUIUTILS_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprland-guiutils](https://github.com/hyprwm/hyprland-guiutils)
- **Purpose**: Lightweight GUI dialogs such as `hyprland-dialog` for displaying error notifications and prompts.
- **Debian Dependencies**: `libqt6core5compat6`, `qt6-base-dev`, `qt6-wayland-dev`, `qt6-wayland`, `qt6-declarative-dev`, `qml6-module-qtcore`, `qt6-3d-dev`, `qt6-5compat-dev`, `libqt6waylandclient6`.
- **Hyprland Stack Dependencies**: None.
- **Dependency Of**: `hyprland` (runtime error popups).
- **Output Artifacts**: `/usr/local/bin/hyprland-dialog`.

---

### 15. `hyprland`
- **Build Script**: `install-scripts/hyprland.sh`
- **Tag Variable**: `HYPRLAND_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/Hyprland](https://github.com/hyprwm/Hyprland)
- **Purpose**: Core dynamic tiling Wayland compositor and window manager.
- **Debian Dependencies**: `cmake`, `ninja-build`, `pkgconf`, `libwayland-dev`, `libxkbcommon-dev`, `libdrm-dev`, `libinput-dev`, `libgbm-dev`, `libcairo2-dev`, `libpango1.0-dev`, `libpixman-1-dev`, `libcanberra-dev`, `libre2-dev`, `libtomlplusplus-dev`, `libudis86-dev`, `lua5.5` (or `lua5.4`), `liblua5.5-dev` (or `liblua5.4-dev`), `xxd`.
- **Hyprland Stack Dependencies**: `aquamarine`, `hyprcursor`, `hyprgraphics`, `hyprland-protocols`, `hyprlang`, `hyprutils`, `hyprwayland-scanner`, `hyprwire`, `wayland-protocols-src`.
- **Dependency Of**: Root desktop environment compositor; all desktop companions, plugins, and portals depend on a running Hyprland instance.
- **Output Artifacts**: `/usr/local/bin/Hyprland`, `/usr/local/bin/hyprland`, `/usr/local/bin/hyprctl`, `/usr/local/bin/hyprpm`, `/usr/local/share/wayland-sessions/hyprland.desktop`.

---

### 16. `hypridle`
- **Build Script**: `install-scripts/hypridle.sh`
- **Tag Variable**: `HYPRIDLE_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hypridle](https://github.com/hyprwm/hypridle)
- **Purpose**: Wayland idle management daemon monitoring user activity and triggering sleep, locking, and display power saving.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libsdbus-c++-dev`, `libwayland-dev`.
- **Hyprland Stack Dependencies**: `hyprlang`, `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: Hyprland session power and idle management.
- **Output Artifacts**: `/usr/local/bin/hypridle`.

---

### 17. `hypriv`
- **Build Script**: `install-scripts/hypriv.sh`
- **Tag Variable**: `HYPRIV_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hypriv](https://github.com/hyprwm/hypriv)
- **Purpose**: High-performance, lightweight Wayland image viewer built with Hyprtoolkit.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libexiv2-dev`.
- **Hyprland Stack Dependencies**: `hyprgraphics`, `hyprtoolkit`, `hyprutils`.
- **Dependency Of**: User desktop environment application.
- **Output Artifacts**: `/usr/local/bin/hypriv`.

---

### 18. `hyprlauncher`
- **Build Script**: `install-scripts/hyprlauncher.sh`
- **Tag Variable**: `HYPRLAUNCHER_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprlauncher](https://github.com/hyprwm/hyprlauncher)
- **Purpose**: Fast GUI application launcher and calculator popup for Hyprland sessions.
- **Debian Dependencies**: `cmake`, `meson`, or `cargo`, `libqalculate-dev`, `pkgconf`.
- **Hyprland Stack Dependencies**: `hyprlang`, `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: Desktop app launching workflows.
- **Output Artifacts**: `/usr/local/bin/hyprlauncher`.

---

### 19. `hyprlock`
- **Build Script**: `install-scripts/hyprlock.sh`
- **Tag Variable**: `HYPRLOCK_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprlock](https://github.com/hyprwm/hyprlock)
- **Purpose**: Fast, GPU-accelerated Wayland screen locking utility with PAM authentication and rich widget support.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libpam0g-dev`, `libgbm-dev`, `libdrm-dev`, `libmagic-dev`, `libaudit-dev`, `libsdbus-c++-dev`, `libcairo2-dev`, `libpango1.0-dev`.
- **Hyprland Stack Dependencies**: `hyprgraphics`, `hyprlang`, `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: Desktop security / session locking.
- **Output Artifacts**: `/usr/local/bin/hyprlock`.

---

### 20. `hyprpaper`
- **Build Script**: `install-scripts/hyprpaper.sh`
- **Tag Variable**: `HYPRPAPER_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprpaper](https://github.com/hyprwm/hyprpaper)
- **Purpose**: Blazing-fast wallpaper daemon with multi-monitor support and runtime socket control.
- **Debian Dependencies**: `cmake`, `ninja-build`, `pkg-config`, `build-essential`, `libwayland-dev`, `libxkbcommon-dev`, `libpixman-1-dev`, `libdrm-dev`, `libmagic-dev`.
- **Hyprland Stack Dependencies**: `hyprgraphics`, `hyprland-protocols`, `hyprlang`, `hyprtoolkit`, `hyprutils`, `hyprwayland-scanner`, `hyprwire`, `wayland-protocols-src`.
- **Dependency Of**: Desktop background rendering and wallpaper management.
- **Output Artifacts**: `/usr/local/bin/hyprpaper`.

---

### 21. `hyprpicker`
- **Build Script**: `install-scripts/hyprpicker.sh`
- **Tag Variable**: `HYPRPICKER_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprpicker](https://github.com/hyprwm/hyprpicker)
- **Purpose**: Wayland screen color picker utility with preview magnifier and clipboard integration.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libwayland-dev`, `libcairo2-dev`, `libpango1.0-dev`, `libxkbcommon-dev`.
- **Hyprland Stack Dependencies**: `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: Dotfiles keybindings and color inspection tools.
- **Output Artifacts**: `/usr/local/bin/hyprpicker`.

---

### 22. `hyprpolkitagent`
- **Build Script**: `install-scripts/hyprpolkitagent.sh`
- **Tag Variable**: `HYPRPOLKITAGENT_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprpolkitagent](https://github.com/hyprwm/hyprpolkitagent)
- **Purpose**: Polkit authentication agent built natively for Hyprland using Hyprtoolkit.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libsdbus-c++-dev`, `libdrm-dev`, `libpixman-1-dev`, `libpolkit-agent-1-dev`, `libpolkit-qt6-1-dev`, `mate-polkit`.
- **Hyprland Stack Dependencies**: `hyprgraphics`, `hyprlang`, `hyprtoolkit`, `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: Privilege elevation dialogs (`pkexec`, system administrative tasks).
- **Output Artifacts**: `/usr/local/libexec/hyprpolkitagent` (or `/usr/local/bin/hyprpolkitagent`), user systemd service.

---

### 23. `hyprpwcenter`
- **Build Script**: `install-scripts/hyprpwcenter.sh`
- **Tag Variable**: `HYPRPWCENTER_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprpwcenter](https://github.com/hyprwm/hyprpwcenter)
- **Purpose**: PipeWire desktop volume and device control panel built with Hyprtoolkit.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libpipewire-0.3-dev`.
- **Hyprland Stack Dependencies**: `hyprtoolkit`, `hyprutils`.
- **Dependency Of**: Audio device configuration and routing in Hyprland.
- **Output Artifacts**: `/usr/local/bin/hyprpwcenter`.

---

### 24. `hyprshutdown`
- **Build Script**: `install-scripts/hyprshutdown.sh`
- **Tag Variable**: `HYPRSHUTDOWN_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprshutdown](https://github.com/hyprwm/hyprshutdown)
- **Purpose**: Helper utility ensuring clean Hyprland session teardown, shutdown, and reboot.
- **Debian Dependencies**: `cmake`, `pkgconf`.
- **Hyprland Stack Dependencies**: `hyprutils`.
- **Dependency Of**: Clean session logout and power menus.
- **Output Artifacts**: `/usr/local/bin/hyprshutdown`.

---

### 25. `hyprsunset`
- **Build Script**: `install-scripts/hyprsunset.sh`
- **Tag Variable**: `HYPRSUNSET_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprsunset](https://github.com/hyprwm/hyprsunset)
- **Purpose**: Wayland gamma and color temperature adjustment tool (blue light reduction).
- **Debian Dependencies**: `cmake`, `pkgconf`, `libwayland-dev`.
- **Hyprland Stack Dependencies**: `hyprlang`, `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: Night mode and screen temperature adjustment keybinds.
- **Output Artifacts**: `/usr/local/bin/hyprsunset`.

---

### 26. `hyprsysteminfo`
- **Build Script**: `install-scripts/hyprsysteminfo.sh`
- **Tag Variable**: `HYPRSYSTEMINFO_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprsysteminfo](https://github.com/hyprwm/hyprsysteminfo)
- **Purpose**: Graphical system diagnostic and information utility displaying hardware, kernel, and compositor status.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libpci-dev`, `qt6-base-dev`, `qt6-wayland-dev`, `xxd`.
- **Hyprland Stack Dependencies**: `hyprutils`.
- **Dependency Of**: System info reporting and bug diagnostics.
- **Output Artifacts**: `/usr/local/bin/hyprsysteminfo`.

---

### 27. `hyprtavern`
- **Build Script**: `install-scripts/hyprtavern.sh`
- **Tag Variable**: `HYPRTAVERN_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/hyprtavern](https://github.com/hyprwm/hyprtavern)
- **Purpose**: Service bus and plugin daemon managing Hyprland plugins and IPC services.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libwayland-dev`, `wlr-protocols`.
- **Hyprland Stack Dependencies**: `hyprland-protocols`, `hyprutils`, `hyprwayland-scanner`, `hyprwire`, `hyprwire-protocols`, `wayland-protocols-src`.
- **Dependency Of**: Hyprland dynamic plugin and service management.
- **Output Artifacts**: `/usr/local/bin/hyprtavern`.

---

### 28. `xdph` (xdg-desktop-portal-hyprland)
- **Build Script**: `install-scripts/xdph.sh`
- **Tag Variable**: `XDPH_TAG`
- **Upstream Repository**: [https://github.com/hyprwm/xdg-desktop-portal-hyprland](https://github.com/hyprwm/xdg-desktop-portal-hyprland)
- **Purpose**: XDG Desktop Portal backend for Hyprland providing screen sharing, screencopy via PipeWire, and global shortcuts.
- **Debian Dependencies**: `cmake`, `pkgconf`, `libdrm-dev`, `libpipewire-0.3-dev`, `libspa-0.2-dev`, `libsdbus-c++-dev`, `libwayland-client0`, `xdg-desktop-portal-gtk`, `wayland-protocols`.
- **Hyprland Stack Dependencies**: `hyprland-protocols`, `hyprlang`, `hyprutils`, `hyprwayland-scanner`.
- **Dependency Of**: WebRTC video calls, OBS screen recording, desktop portal integrations.
- **Output Artifacts**: `/usr/lib/xdg-desktop-portal-hyprland`, `/usr/share/xdg-desktop-portal/portals/hyprland.portal`.

---

## Build Execution Order in `Debian-Hyprland`

When building the stack from source (in `install.sh` and `update-hyprland.sh`), components must be built in an order that strictly satisfies dependencies:

1. `hyprutils.sh`
2. `hyprlang.sh`
3. `hyprcursor.sh`
4. `hyprwayland-scanner.sh`
5. `aquamarine.sh`
6. `hyprgraphics.sh`
7. `hyprland-qt-support.sh`
8. `hyprtoolkit.sh`
9. `hyprtoolkit-lua.sh`
10. `hyprland-guiutils.sh`
11. `hyprland-protocols.sh`
12. `wayland-protocols-src.sh`
13. `xkbcommon.sh` (if compiling from source)
14. `hyprwire.sh`
15. `hyprwire-protocols.sh`
16. **`hyprland.sh`** (core compositor)
17. Downstream applications:
    - `hyprpolkitagent.sh`
    - `hyprlock.sh`
    - `hypridle.sh`
    - `hyprpicker.sh`
    - `hyprpaper.sh`
    - `hyprshutdown.sh`
    - `hyprpwcenter.sh`
    - `hyprtavern.sh`
    - `hyprsunset.sh`
    - `hyprlauncher.sh`
    - `hyprsysteminfo.sh`
    - `hypriv.sh`
    - `xdph.sh`
