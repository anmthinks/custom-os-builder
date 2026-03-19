#!/bin/bash
echo "Installing dummy system to test EFI dependencies..."
mkdir -p /workspace/test_root/boot/efi/EFI/fedora/fonts
dnf --installroot=/workspace/test_root install -y grub2-efi-x64 shim-x64 grub2-common

echo "Installed files in test_root:"
find /workspace/test_root/boot/efi/EFI -type f
find /workspace/test_root/usr/share/grub/ -type f
