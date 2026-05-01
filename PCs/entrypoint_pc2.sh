#!/bin/bash

# 1. Configurar contraseña de VNC (password: 'password')
mkdir -p ~/.vnc
echo "password" | vncpasswd -f > ~/.vnc/passwd
chmod 600 ~/.vnc/passwd

# 2. Iniciar servidor X virtual y VNC
export DISPLAY=:1
Xvfb :1 -screen 0 1280x800x24 &
sleep 2
startxfce4 &
x11vnc -display :1 -nopw -listen localhost -xkb -forever &

# 3. Iniciar noVNC
/usr/share/novnc/utils/launch.sh --vnc localhost:5900 --listen 6080
