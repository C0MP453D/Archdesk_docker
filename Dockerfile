# ============================================================
#  Arch Linux + XFCE4 + TigerVNC + noVNC + Firefox
#  Deploy target : Railway.com
#  Access        : https://<your-app>.railway.app  (noVNC web)
#  No password   : VNC runs without auth
# ============================================================
FROM archlinux:latest

# ── 1. System update & base tools ───────────────────────────
RUN pacman -Syu --noconfirm && \
    pacman -S --noconfirm --needed \
        base-devel \
        wget curl git \
        xorg-server xorg-xinit xorg-xrandr xorg-xdpyinfo \
        xterm \
        dbus \
        sudo \
        which \
        procps-ng \
        net-tools \
        python \
        python-pip \
        python-setuptools \
        nodejs \
        npm

# ── 2. XFCE4 desktop ────────────────────────────────────────
RUN pacman -S --noconfirm --needed \
        xfce4 \
        xfce4-goodies \
        xfce4-terminal \
        thunar \
        mousepad \
        ristretto \
        xarchiver

# ── 3. TigerVNC ─────────────────────────────────────────────
RUN pacman -S --noconfirm --needed tigervnc

# ── 4. Firefox ──────────────────────────────────────────────
RUN pacman -S --noconfirm --needed firefox

# ── 5. noVNC (web-based VNC viewer) ─────────────────────────
RUN git clone --depth 1 https://github.com/novnc/noVNC.git /opt/noVNC && \
    git clone --depth 1 https://github.com/novnc/websockify.git /opt/noVNC/utils/websockify

# ── 6. Create non-root user "user" (no password) ───────────
RUN useradd -m -s /bin/bash user && \
    echo "user ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers && \
    passwd -d user

# ── 7. VNC server config (no password) ──────────────────────
USER user
RUN mkdir -p /home/user/.vnc

# xstartup: launch XFCE4 session
RUN printf '#!/bin/sh\n\
unset SESSION_MANAGER\n\
unset DBUS_SESSION_BUS_ADDRESS\n\
export XDG_SESSION_TYPE=x11\n\
exec startxfce4\n' > /home/user/.vnc/xstartup && \
    chmod +x /home/user/.vnc/xstartup

# VNC config: no authentication
RUN printf 'session=xfce\n\
geometry=1280x768\n\
localhost=no\n\
SecurityTypes=None\n\
AlwaysShared=1\n' > /home/user/.vnc/config

USER root

# ── 8. Entrypoint script ─────────────────────────────────────
# Railway exposes $PORT; noVNC listens on $PORT, proxies to VNC :1 (5901)
RUN printf '#!/bin/bash\n\
set -e\n\
\n\
# Use Railway PORT or default 8080\n\
export NOVNC_PORT="${PORT:-8080}"\n\
export VNC_DISPLAY=":1"\n\
export VNC_PORT="5901"\n\
export DISPLAY="${VNC_DISPLAY}"\n\
\n\
echo ">>> Starting dbus..."\n\
mkdir -p /run/dbus\n\
dbus-daemon --system --fork || true\n\
\n\
echo ">>> Starting VNC server on ${VNC_DISPLAY} (no password)..."\n\
su -c "vncserver ${VNC_DISPLAY} \\\n\
    -geometry 1280x768 \\\n\
    -depth 24 \\\n\
    -localhost no \\\n\
    -SecurityTypes None \\\n\
    -AlwaysShared \\\n\
    -fg &" user\n\
\n\
# Wait for VNC to be ready\n\
echo ">>> Waiting for VNC to start..."\n\
for i in $(seq 1 20); do\n\
    if su -c "DISPLAY=${VNC_DISPLAY} xdpyinfo" user > /dev/null 2>&1; then\n\
        echo ">>> VNC ready!"\n\
        break\n\
    fi\n\
    sleep 1\n\
done\n\
\n\
echo ">>> Starting noVNC on port ${NOVNC_PORT}..."\n\
/opt/noVNC/utils/novnc_proxy \\\n\
    --vnc localhost:${VNC_PORT} \\\n\
    --listen ${NOVNC_PORT} \\\n\
    --web /opt/noVNC &\n\
\n\
echo ""\n\
echo "============================================"\n\
echo "  Desktop ready!"\n\
echo "  noVNC Web UI  -> port ${NOVNC_PORT}"\n\
echo "  VNC direct    -> port ${VNC_PORT}"\n\
echo "  No password required"\n\
echo "============================================"\n\
echo ""\n\
\n\
# Keep container alive\n\
wait\n' > /entrypoint.sh && chmod +x /entrypoint.sh

# ── 9. Expose port (Railway uses $PORT dynamically) ──────────
EXPOSE 8080

# ── 10. Start ────────────────────────────────────────────────
CMD ["/entrypoint.sh"]
