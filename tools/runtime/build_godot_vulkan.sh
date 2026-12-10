#!/bin/bash
cd /tmp/godot-src-probe
export PATH=/tmp/pcbin:/tmp/gdvenv/bin:$PATH
export PKG_CONFIG_PATH=/tmp/zlib-prefix/lib/pkgconfig:/tmp/expat-prefix/lib/pkgconfig:/tmp/drm-prefix/lib/pkgconfig
exec /tmp/gdvenv/bin/scons -j2 platform=linuxbsd target=editor arch=x86_64 \
  vulkan=yes opengl3=yes x11=yes wayland=no \
  use_volk=yes use_sowrap=yes \
  dbus=no fontconfig=no udev=no pulseaudio=no alsa=no \
  use_static_cpp=yes lto=none \
  production=no deprecated=no \
  > /tmp/godot_rebuild.log 2>&1
