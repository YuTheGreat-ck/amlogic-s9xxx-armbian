#!/bin/bash
# One-time first-boot trim for S905L-E900V21C (wired-only, no docker)
set +e
LOG=/root/ophub-trim.log
exec >>"$LOG" 2>&1
echo "[$(date)] trim start"
[ -f /etc/.ophub_trimmed ] && { echo "already done"; exit 0; }

export DEBIAN_FRONTEND=noninteractive
[ -r /etc/default/ophub-trim ] && . /etc/default/ophub-trim
ENABLE_MODULE_SLIM="${ENABLE_MODULE_SLIM:-no}"

purge_installed() {
    local want="$*" have="" p
    for p in $want; do
        dpkg -s "$p" >/dev/null 2>&1 && have="$have $p"
    done
    [ -n "$have" ] && apt-get -y purge $have
    return 0
}

# 1 dev toolchain
purge_installed build-essential gcc g++ cpp make automake autoconf autotools-dev m4 flex bison \
  binutils binutils-common binutils-aarch64-linux-gnu gcc-12 g++-12 cpp-12 \
  libgcc-12-dev libstdc++-12-dev libc6-dev linux-libc-dev \
  libasan8 libtsan2 libubsan1 libhwasan0 liblsan0 libitm1 \
  dkms device-tree-compiler pahole libnl-3-dev libnl-genl-3-dev \
  libwrap0-dev libnsl-dev libtirpc-dev rpcsvc-proto

# 2 test / misc (keep pv+expect: armbian-config depends on them)
purge_installed iperf3 iozone3 stress fping vnstat smartmontools hdparm i2c-tools \
  evtest fbset mc mc-data screen toilet toilet-fonts \
  figlet qrencode html2text f3 iotop

# 3 headless: boot splash / fonts (keep console-setup/keyboard/xkb)
purge_installed plymouth plymouth-label plymouth-themes libplymouth5 armbian-plymouth-theme \
  fonts-cantarell fonts-dejavu-core fontconfig fontconfig-config

# 4 shell back to bash
chsh -s /bin/bash root 2>/dev/null
purge_installed armbian-zsh zsh zsh-common

# 5 locales (glibc ships C.UTF-8)
purge_installed locales

# 6 apt extras
purge_installed aptitude aptitude-common apt-file command-not-found debsums

# 7 unused network services
purge_installed openvpn network-manager-openvpn nfs-common rpcbind rng-tools-debian unattended-upgrades

# 8 bt userspace only (keep wpasupplicant/libbluetooth3/iw/rfkill/wireless-regdb: NM deps)
purge_installed bluez bluetooth avahi-autoipd

# 9 cleanup
apt-get -y autoremove --purge
apt-get -y clean
rm -rf /var/lib/apt/lists/* 2>/dev/null

# 10 file-level prune
rm -rf /usr/lib/firmware/brcm /usr/lib/firmware/rtw89 /usr/lib/firmware/aic8800 \
       /usr/lib/firmware/aic8800_sdio /usr/lib/firmware/uwe5622 /usr/lib/firmware/ap6212 \
       /usr/lib/firmware/ap6275p /usr/lib/firmware/intel 2>/dev/null
rm -f /usr/lib/firmware/iwlwifi-*.ucode 2>/dev/null
rm -rf /usr/share/doc/* /usr/share/man/* 2>/dev/null
find /usr/share/locale -mindepth 1 -maxdepth 1 -type d ! -name 'en*' ! -name 'C*' -exec rm -rf {} + 2>/dev/null
KEEPDTB=/boot/dtb/amlogic/meson-gxl-s905l-venz-v10.dtb
[ -f "$KEEPDTB" ] && find /boot/dtb/amlogic -maxdepth 1 -name '*.dtb' ! -name 'meson-gxl-s905l-venz-v10.dtb' -delete 2>/dev/null

# 11 optional kernel-module slim (default off, enable via /etc/default/ophub-trim)
if [ "$ENABLE_MODULE_SLIM" = "yes" ]; then
    K="/lib/modules/$(uname -r)/kernel"
    for d in drivers/net/wireless drivers/bluetooth drivers/staging drivers/media drivers/infiniband sound; do
        rm -rf "${K:?}/${d:?}"
    done
    depmod -a 2>/dev/null
fi

# 12 regenerate initramfs after firmware/module removal
update-initramfs -u >/dev/null 2>&1 || true

# 13 lock kernel: hold kernel packages so apt never upgrades them
KPKGS="$(dpkg-query -W -f='${Package}\n' 'linux-image*' 'linux-dtb*' 'linux-headers*' 'linux-libc-dev' 2>/dev/null | tr '\n' ' ')"
[ -n "$KPKGS" ] && apt-mark hold $KPKGS

# 14 enforce hostname
hostnamectl set-hostname E900V21C 2>/dev/null || printf 'E900V21C\n' >/etc/hostname

touch /etc/.ophub_trimmed
echo "[$(date)] trim done"
