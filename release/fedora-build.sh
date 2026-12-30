#!/usr/bin/env bash
# Run in a disposable Fedora container with the checkout mounted read-only.
set -euo pipefail
dnf install -y cmake gcc-c++ make rpm-build redhat-rpm-config qt6-qtbase-devel qt6-qtdeclarative-devel tar gzip git-core policycoreutils selinux-policy-targeted
v=$(awk '/^Version:/{print $2}' /src/linux/fedora/packaging/wg-tray.spec)
mkdir -p /tmp/rpm/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
cp "/out/wg-tray-$v.tar.gz" /tmp/rpm/SOURCES/
rpmbuild -bb --define "_topdir /tmp/rpm" --define '_smp_mflags -j3' /src/linux/fedora/packaging/wg-tray.spec
files=(/tmp/rpm/RPMS/x86_64/wg-tray-"$v"-*.x86_64.rpm)
[[ ${#files[@]} == 1 && -s ${files[0]} ]]
rpm -qpl "${files[0]}" | grep -Fx /usr/libexec/wg-tray-helper
cp "${files[0]}" "/out/wg-tray-$v.fc44.x86_64.rpm"
# Link the shipped CIL against the actual Fedora policy inside this disposable
# container. Never load a policy into the runner kernel.
rpm -qpl "${files[0]}" 2>/dev/null | grep -Fx /usr/share/wg-tray/wgtray.cil
rpm -qpl "${files[0]}" | grep -Fx /usr/lib/tmpfiles.d/wg-tray.conf
semodule -n -s targeted -X 200 -i /src/linux/fedora/packaging/wgtray.cil
semodule -s targeted -lfull | grep -w wgtray
semodule -n -s targeted -X 200 -r wgtray
