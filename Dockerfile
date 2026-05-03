# ============================================================
#  Arch Linux + XFCE4 + TigerVNC + noVNC + Firefox
#  Deploy target : Railway.com
#  DEBUG VERSION : verbose logging di setiap step
# ============================================================
FROM archlinux:latest

# ── 1. System update ────────────────────────────────────────
RUN echo ">>> [1/10] Updating system..." && \
    pacman -Syu --noconfirm 2>&1 && \
    echo ">>> [1/10] DONE"

# ── 2. Base tools ───────────────────────────────────────────
RUN echo ">>> [2/10] Installing base tools..." && \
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
        python-setuptools 2>&1 && \
    echo ">>> [2/10] DONE"

# ── 3. XFCE4 desktop ────────────────────────────────────────
RUN echo ">>> [3/10] Installing XFCE4..." && \
    pacman -S --noconfirm --needed \
        xfce4 \
        xfce4-goodies \
        xfce4-terminal \
        thunar \
        mousepad \
        ristretto \
        xarchiver 2>&1 && \
    echo ">>> [3/10] DONE"

# ── 4. TigerVNC ─────────────────────────────────────────────
RUN echo ">>> [4/10] Installing TigerVNC..." && \
    pacman -S --noconfirm --needed tigervnc 2>&1 && \
    which vncserver && vncserver --version 2>&1 || true && \
    echo ">>> [4/10] DONE"

# ── 5. Firefox ──────────────────────────────────────────────
RUN echo ">>> [5/10] Installing Firefox..." && \
    pacman -S --noconfirm --needed firefox 2>&1 && \
    which firefox && \
    echo ">>> [5/10] DONE"

# ── 6. noVNC + websockify via pip ───────────────────────────
RUN echo ">>> [6/10] Installing noVNC + websockify + numpy..." && \
    git clone --depth 1 https://github.com/novnc/noVNC.git /opt/noVNC 2>&1 && \
    echo "    noVNC cloned OK" && \
    pip install numpy websockify --break-system-packages 2>&1 && \
    echo "    pip install OK" && \
    which websockify && websockify --version 2>&1 && \
    python -c "import numpy; print('numpy version:', numpy.__version__)" && \
    python -c "import websockify; print('websockify OK')" && \
    echo ">>> [6/10] DONE"

# ── 7. Create user ──────────────────────────────────────────
RUN echo ">>> [7/10] Creating user..." && \
    useradd -m -s /bin/bash user && \
    echo "user ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers && \
    passwd -d user && \
    echo "    User 'user' created, no password" && \
    echo ">>> [7/10] DONE"

# ── 8. VNC config ───────────────────────────────────────────
USER user
RUN echo ">>> [8/10] Configuring VNC..." && \
    mkdir -p /home/user/.vnc && \
    printf '#!/bin/sh\nunset SESSION_MANAGER\nunset DBUS_SESSION_BUS_ADDRESS\nexport XDG_SESSION_TYPE=x11\nexport XDG_RUNTIME_DIR=/tmp/runtime-user\nmkdir -p $XDG_RUNTIME_DIR\nexec startxfce4\n' > /home/user/.vnc/xstartup && \
    chmod 755 /home/user/.vnc/xstartup && \
    printf 'session=xfce\ngeometry=1280x768\nlocalhost=no\nSecurityTypes=None\nAlwaysShared=1\n' > /home/user/.vnc/config && \
    echo "    xstartup:" && cat /home/user/.vnc/xstartup && \
    echo "    config:" && cat /home/user/.vnc/config && \
    echo ">>> [8/10] DONE"

USER root

# ── 9. Entrypoint ───────────────────────────────────────────
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh && echo ">>> [9/10] entrypoint.sh copied OK"

# ── 10. Final check ─────────────────────────────────────────
RUN echo ">>> [10/10] Final image check..." && \
    pacman -Q tigervnc xfce4 firefox python 2>&1 && \
    pip list 2>/dev/null | grep -iE "numpy|websockify" && \
    ls /opt/noVNC/vnc.html && \
    ls -la /entrypoint.sh && \
    echo ">>> [10/10] DONE - Image build complete"

EXPOSE 8080
CMD ["/entrypoint.sh"]
