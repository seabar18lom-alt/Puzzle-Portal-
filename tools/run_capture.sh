#!/bin/sh
# v1.3.0 실제 렌더 캡처: Xvfb(:99) + Godot OpenGL(llvmpipe)
set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
GODOT=/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
XR=/workspace/tools/xroot
OUT="${1:-/workspace/tmp/v130_shots}"
export LD_LIBRARY_PATH=$XR/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH

cat > /tmp/xkbcomp <<'XEOF'
#!/bin/sh
export LD_LIBRARY_PATH=/workspace/tools/xroot/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH
exec /workspace/tools/xroot/usr/bin/xkbcomp "$@"
XEOF
chmod +x /tmp/xkbcomp
mkdir -p /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix

$XR/usr/bin/Xvfb_patched :99 -screen 0 1280x720x24 -nolisten tcp -xkbdir $XR/usr/share/X11/xkb >/tmp/xvfb_v130.log 2>&1 &
XVFB_PID=$!
sleep 3

DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe "$GODOT" --path "$REPO" -s res://tools/capture_v130.gd -- --out "$OUT" 2>&1 | grep -vE "^$" | tail -60
RC=$?
kill $XVFB_PID 2>/dev/null || true
exit $RC
