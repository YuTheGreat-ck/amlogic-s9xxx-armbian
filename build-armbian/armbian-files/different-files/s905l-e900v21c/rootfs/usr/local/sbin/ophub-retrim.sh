#!/bin/bash
set +e
LOG=/root/ophub-retrim.log
exec >>"$LOG" 2>&1
echo "[$(date)] retrim start"
[ -r /etc/default/ophub-trim ] && . /etc/default/ophub-trim

KPKGS="$(dpkg-query -W -f='${Package}\n' 'linux-image*' 'linux-dtb*' 'linux-headers*' 'linux-libc-dev' 2>/dev/null | tr '\n' ' ')"
[ -n "$KPKGS" ] && apt-mark hold $KPKGS

KEEPDTB=/boot/dtb/amlogic/meson-gxl-s905l-venz-v10.dtb
[ -f "$KEEPDTB" ] && find /boot/dtb/amlogic -maxdepth 1 -name '*.dtb' ! -name 'meson-gxl-s905l-venz-v10.dtb' -delete 2>/dev/null

if [ "${ENABLE_MODULE_SLIM:-no}" = "yes" ]; then
    # Prefer the kernel explicitly passed by armbian-update, otherwise the running kernel
    KVER="${1:-$(uname -r)}"
    [ -d "/lib/modules/$KVER/kernel" ] || KVER="$(ls -1 /lib/modules 2>/dev/null | sort -V | tail -n1)"
    if [ -n "$KVER" ]; then
        K="/lib/modules/$KVER/kernel"
        for d in drivers/net/wireless drivers/bluetooth drivers/staging drivers/media drivers/infiniband sound; do
            rm -rf "${K:?}/${d:?}"
        done
        depmod -a "$KVER" 2>/dev/null
    fi
fi
update-initramfs -u >/dev/null 2>&1 || true
echo "[$(date)] retrim done"
