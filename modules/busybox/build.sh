#!/bin/sh
set -eu

BUSYBOX_VERSION=${BUSYBOX_VERSION:-"1.38.0"}
DROP=/usr/src/modules/busybox/busybox.drop

mkdir -p /usr/src/busybox
cd /usr/src/busybox
curl -sSL "https://busybox.net/downloads/busybox-${BUSYBOX_VERSION}.tar.bz2" -o busybox.tar.bz2
tar xjf busybox.tar.bz2 --strip-components=1
(/bin/busybox bbconfig > .config 2>/dev/null || make defconfig)
while IFS= read -r _applet || [ -n "${_applet}" ]; do
    case "${_applet}" in ''|\#*) continue ;; esac
    _cfg=$(printf '%s' "${_applet}" | tr '[:lower:]' '[:upper:]' | tr '.-' '_')
    case "${_cfg}" in NBD_CLIENT) _cfg=NBDCLIENT ;; esac
    _cfg="CONFIG_${_cfg}"
    if grep -q "^${_cfg}=" .config; then sed -i "s/^${_cfg}=.*$/# ${_cfg} is not set/" .config;
    else echo "busybox drop has no CONFIG option, skipping: ${_applet}" >&2; fi
done < "${DROP}"
if grep -q "^# CONFIG_STATIC is not set" .config; then sed -i "s/^# CONFIG_STATIC is not set$/CONFIG_STATIC=y/" .config; fi
yes "" | make oldconfig >/dev/null 2>&1
make -j$(nproc 2>/dev/null || echo 2)
./busybox sh -c 'echo busybox self-test ok'
_applets=$(./busybox --list)
for _a in sh ash echo tar grep; do printf '%s\n' "${_applets}" | grep -qx "${_a}" || { echo "busybox: required applet missing: ${_a}" >&2; exit 1; }; done
for _a in crond httpd telnetd inetd crontab sendmail nc wget ip mount free top ps dpkg dpkg-deb; do if printf '%s\n' "${_applets}" | grep -qx "${_a}"; then echo "busybox: dropped applet present: ${_a}" >&2; exit 1; fi; done
mkdir -p \
            /rootfs/usr/local/bin \
            /rootfs/usr/share/busybox \
            /rootfs/container/base/modules/busybox
cp ./busybox /rootfs/usr/local/bin/busybox
cp "${DROP}" /rootfs/usr/share/busybox/busybox.drop
cp \
        /usr/src/modules/busybox/run-deps.alpine \
        /usr/src/modules/busybox/run-deps.debian \
    /rootfs/container/base/modules/busybox/
# NOTE: applet symlinks are intentionally NOT created here. They are installed
# post-apt via `busybox --install` in the Containerfile (debian), so GNU tools
# (tar, dpkg-deb, ...) are never shadowed while apt/dpkg run.
