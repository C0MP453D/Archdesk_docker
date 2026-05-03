#!/bin/bash
# =============================================================
#  ENTRYPOINT - full debug mode
# =============================================================
set -e

echo ""
echo "======================================================"
echo "  STARTUP DEBUG INFO"
echo "======================================================"
echo "  Date        : $(date)"
echo "  User        : $(whoami)"
echo "  PORT env    : ${PORT:-NOT_SET}"
echo "  OS          : $(uname -a)"
echo "======================================================"
echo ""

# ── Port setup ──────────────────────────────────────────────
export NOVNC_PORT="${PORT:-8080}"
export VNC_DISPLAY=":1"
export VNC_PORT="5901"
export DISPLAY="${VNC_DISPLAY}"

echo ">>> Config: noVNC port=${NOVNC_PORT} | VNC display=${VNC_DISPLAY} | VNC port=${VNC_PORT}"

# ── Check binaries ──────────────────────────────────────────
echo ""
echo ">>> [CHECK] Binaries..."
which vncserver    && echo "    [OK] vncserver"    || { echo "    [ERR] vncserver NOT FOUND";   exit 1; }
which websockify   && echo "    [OK] websockify"   || { echo "    [ERR] websockify NOT FOUND";  exit 1; }
which startxfce4  && echo "    [OK] startxfce4"  || { echo "    [ERR] startxfce4 NOT FOUND";  exit 1; }
which xdpyinfo    && echo "    [OK] xdpyinfo"    || echo "    [WARN] xdpyinfo not found"
which firefox     && echo "    [OK] firefox"     || echo "    [WARN] firefox not found"
ls /opt/noVNC/vnc.html && echo "    [OK] noVNC web files" || { echo "    [ERR] noVNC files MISSING"; exit 1; }

# ── Python deps ─────────────────────────────────────────────
echo ""
echo ">>> [CHECK] Python deps..."
python -c "import numpy; print('    [OK] numpy', numpy.__version__)"       || echo "    [WARN] numpy not available - HyBi will be slower"
python -c "import websockify; print('    [OK] websockify imported')"       || echo "    [WARN] websockify import issue"

# ── dbus ────────────────────────────────────────────────────
echo ""
echo ">>> Starting dbus..."
mkdir -p /run/dbus
dbus-daemon --system --fork 2>&1 && echo "    [OK] dbus started" || echo "    [WARN] dbus failed (non-fatal, continuing)"

# ── Clean stale X locks ─────────────────────────────────────
echo ""
echo ">>> Cleaning stale X locks..."
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 2>/dev/null && echo "    [OK] locks cleaned" || echo "    [OK] no stale locks"

# ── VNC server ──────────────────────────────────────────────
echo ""
echo ">>> Starting VNC server on ${VNC_DISPLAY}..."
su - user -c "vncserver ${VNC_DISPLAY} \
    -geometry 1280x768 \
    -depth 24 \
    -localhost no \
    -SecurityTypes None \
    -AlwaysShared" 2>&1

VNC_EXIT=$?
if [ $VNC_EXIT -ne 0 ]; then
    echo ""
    echo "    [ERR] vncserver exited with code ${VNC_EXIT}"
    echo "    --- VNC log ---"
    cat /home/user/.vnc/*.log 2>/dev/null || echo "    (no log file found)"
    exit 1
fi
echo "    [OK] vncserver started"

# ── Wait for VNC display ────────────────────────────────────
echo ""
echo ">>> Waiting for X display to be ready (max 30s)..."
READY=0
for i in $(seq 1 30); do
    if su - user -c "DISPLAY=${VNC_DISPLAY} xdpyinfo" > /dev/null 2>&1; then
        echo "    [OK] X display ready (${i}s)"
        READY=1
        break
    fi
    printf "    ... ${i}/30\r"
    sleep 1
done

if [ $READY -eq 0 ]; then
    echo ""
    echo "    [ERR] X display NOT ready after 30s - dumping logs:"
    echo "    --- VNC log ---"
    cat /home/user/.vnc/*.log 2>/dev/null || echo "    (no log)"
    exit 1
fi

# ── websockify / noVNC ──────────────────────────────────────
echo ""
echo ">>> Starting websockify on port ${NOVNC_PORT}..."
websockify \
    --web /opt/noVNC \
    --wrap-mode ignore \
    --log-file /tmp/websockify.log \
    "${NOVNC_PORT}" \
    "localhost:${VNC_PORT}" &

WS_PID=$!
sleep 2

if kill -0 $WS_PID 2>/dev/null; then
    echo "    [OK] websockify running (PID=${WS_PID})"
else
    echo "    [ERR] websockify crashed immediately"
    echo "    --- websockify log ---"
    cat /tmp/websockify.log 2>/dev/null || echo "    (no log)"
    exit 1
fi

# ── Done ────────────────────────────────────────────────────
echo ""
echo "======================================================"
echo "  DESKTOP READY"
echo "  Open : https://YOUR-APP.up.railway.app/vnc.html"
echo "  Port : ${NOVNC_PORT}"
echo "  Auth : none (no password)"
echo "======================================================"
echo ""

# Stream logs to stdout so Railway can show them
tail -f /home/user/.vnc/*.log /tmp/websockify.log 2>/dev/null &

# Keep container alive
wait $WS_PID
