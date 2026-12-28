#!/bin/bash
set -euxo pipefail

export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C

echo "oppo-a5s" > /etc/hostname
cat > /etc/fstab <<'EOF'
# Oppo A5s Linux rootfs (mounted by initrd)
EOF
cat > /etc/hosts <<'EOF'
127.0.0.1 localhost oppo-a5s
::1       localhost ip6-localhost ip6-loopback
EOF

cat > /etc/apt/sources.list <<'EOF'
deb http://deb.debian.org/debian bookworm main contrib non-free non-free-firmware
deb http://deb.debian.org/debian-security bookworm-security main contrib non-free non-free-firmware
deb http://deb.debian.org/debian bookworm-updates main contrib non-free non-free-firmware
EOF

cat > /usr/sbin/policy-rc.d <<'EOF'
#!/bin/sh
exit 101
EOF
chmod +x /usr/sbin/policy-rc.d

apt-get update
apt-get install -y --no-install-recommends \
  systemd systemd-sysv udev kmod dbus sudo nano ca-certificates curl wget \
  openssh-server iproute2 iputils-ping iw wpasupplicant udhcpd wireless-tools \
  net-tools usbutils htop psmisc procps evtest fbset e2fsprogs locales \
  aircrack-ng tcpdump \
  xserver-xorg-core xserver-xorg-video-fbdev xserver-xorg-input-libinput \
  xserver-xorg-legacy xinit x11-xserver-utils \
  matchbox-window-manager matchbox-panel matchbox-desktop fluxbox \
  pcmanfm lxterminal onboard netsurf-gtk fonts-dejavu-core

sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen
locale-gen en_US.UTF-8 || true

echo "root:12345678" | chpasswd
if ! id -u mc >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G sudo,video,input,audio,netdev,plugdev mc
fi
echo "mc:12345678" | chpasswd
echo "mc ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/mc
chmod 0440 /etc/sudoers.d/mc

mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/99-a5s.conf <<'EOF'
PermitRootLogin yes
PasswordAuthentication yes
EOF
ssh-keygen -A

mkdir -p /etc/X11/xorg.conf.d
cat > /etc/X11/Xwrapper.config <<'EOF'
allowed_users=anybody
needs_root_rights=yes
EOF

cat > /usr/local/sbin/a5s-usb0.sh <<'EOF'
#!/bin/sh
mkdir -p /sys/kernel/config
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config 2>/dev/null || true
[ -w /sys/class/udc/musb-hdrc/device/cmode ] && echo 2 > /sys/class/udc/musb-hdrc/device/cmode 2>/dev/null || true

G=/sys/kernel/config/usb_gadget/g1
if [ -d /sys/kernel/config/usb_gadget ] && [ ! -d "$G" ]; then
  mkdir -p "$G"
  echo 0x1d6b > "$G/idVendor"
  echo 0x0104 > "$G/idProduct"
  echo 0x0100 > "$G/bcdDevice"
  echo 0x0200 > "$G/bcdUSB"
  mkdir -p "$G/strings/0x409"
  echo "a5sdeb01" > "$G/strings/0x409/serialnumber"
  echo "OPPO" > "$G/strings/0x409/manufacturer"
  echo "Oppo A5s Debian" > "$G/strings/0x409/product"
  mkdir -p "$G/configs/c.1/strings/0x409"
  echo "RNDIS" > "$G/configs/c.1/strings/0x409/configuration"
  echo 250 > "$G/configs/c.1/MaxPower"
  mkdir -p "$G/functions/rndis.usb0"
  ln -sf "$G/functions/rndis.usb0" "$G/configs/c.1/"
  UDC=$(ls /sys/class/udc 2>/dev/null | head -n 1)
  [ -n "$UDC" ] && echo "$UDC" > "$G/UDC"
fi

for i in 1 2 3 4 5; do
  ip link show usb0 >/dev/null 2>&1 && break
  sleep 0.3
done

if ip link show usb0 >/dev/null 2>&1; then
  ip addr flush dev usb0 2>/dev/null || true
  ip addr add 192.168.7.2/24 dev usb0
  ip link set usb0 up
  mkdir -p /var/lib/misc
  touch /var/lib/misc/udhcpd.leases
fi
EOF
chmod +x /usr/local/sbin/a5s-usb0.sh

cat > /usr/local/sbin/a5s-mtk-wifi.sh <<'EOF'
#!/bin/sh
mkdir -p /vendor
if [ ! -d /vendor/lib/modules ] && [ -b /dev/mmcblk0p35 ]; then
  mount -o ro /dev/mmcblk0p35 /vendor 2>/dev/null || true
fi
for m in wmt_drv.ko wmt_chrdev_wifi.ko wlan_drv_gen4m.ko; do
  [ -f "/vendor/lib/modules/$m" ] && insmod "/vendor/lib/modules/$m" 2>/dev/null || true
done
exit 0
EOF
chmod +x /usr/local/sbin/a5s-mtk-wifi.sh

cat > /etc/systemd/system/a5s-usb0.service <<'EOF'
[Unit]
Description=Oppo A5s USB RNDIS Gadget
DefaultDependencies=no
Before=network-pre.target ssh.service
Wants=network-pre.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/a5s-usb0.sh

[Install]
WantedBy=sysinit.target
EOF

cat > /etc/systemd/system/a5s-udhcpd.service <<'EOF'
[Unit]
Description=DHCP server on usb0
After=a5s-usb0.service
Requires=a5s-usb0.service

[Service]
Type=simple
ExecStart=/usr/sbin/udhcpd -f -S /etc/udhcpd.conf
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/a5s-fb-refresh.service <<'EOF'
[Unit]
Description=Oppo A5s mtkfb pan-display refresher
After=local-fs.target

[Service]
Type=simple
ExecStartPre=/bin/sh -c 'for b in /sys/class/leds/lcd-backlight/brightness /sys/class/backlight/*/brightness; do [ -w "$b" ] && echo 1200 > "$b" || true; done'
ExecStart=/usr/bin/fb_refresh
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/a5s-powerd.service <<'EOF'
[Unit]
Description=Oppo A5s power key handler
After=systemd-udevd.service

[Service]
Type=simple
ExecStart=/usr/bin/powerd
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/a5s-mtk-wifi.service <<'EOF'
[Unit]
Description=Load Oppo A5s MediaTek Wi-Fi kernel modules
After=local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/a5s-mtk-wifi.sh

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/a5s-x11.service <<'EOF'
[Unit]
Description=Oppo A5s X11 Desktop (Matchbox + Onboard)
After=a5s-fb-refresh.service dbus.service systemd-user-sessions.service
Wants=a5s-fb-refresh.service dbus.service

[Service]
Type=simple
User=mc
Environment=HOME=/home/mc
Environment=DISPLAY=:0
ExecStart=/usr/bin/xinit /home/mc/.xinitrc -- :0 -nolisten tcp vt1
Restart=on-failure
RestartSec=3

[Install]
WantedBy=graphical.target
EOF

cat > /home/mc/.xinitrc <<'EOF'
#!/bin/sh
xset s off -dpms 2>/dev/null || true
matchbox-panel &
matchbox-desktop &
onboard &
lxterminal &
exec matchbox-window-manager -use_titlebar yes
EOF
chown mc:mc /home/mc/.xinitrc
chmod +x /home/mc/.xinitrc

systemctl set-default graphical.target
systemctl disable udhcpd || true
systemctl enable ssh a5s-usb0 a5s-udhcpd a5s-fb-refresh a5s-powerd a5s-mtk-wifi a5s-x11
rm -f /usr/sbin/policy-rc.d

# Trim image size so Debian Bookworm fits comfortably inside /cache (~242 MB)
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*.deb \
       /usr/share/doc/* /usr/share/man/* /usr/share/info/* \
       /tmp/* /var/tmp/*
rm -f /usr/bin/qemu-aarch64-static
