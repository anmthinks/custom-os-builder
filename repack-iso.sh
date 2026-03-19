#!/bin/bash
set -e

# Parameters
INPUT_ISO="${1:-Custom-OS.iso}"
OUTPUT_ISO="${2:-Custom-OS-EFI.iso}"

# Use basename for internal logic while preserving paths for xorriso
INPUT_ISO_BASE=$(basename "$INPUT_ISO")
OUTPUT_ISO_BASE=$(basename "$OUTPUT_ISO")

WORKSPACE="/workspace/repack-tmp"

echo "=== Starting EFI repack in $WORKSPACE ==="

# 0. Ensure required tools are installed
echo "Checking for required tools..."
REQUIRED_TOOLS="dnf-plugins-core cpio squashfs-tools e2fsprogs dosfstools mtools xorriso syslinux"
for tool in $REQUIRED_TOOLS; do
    if ! rpm -q "$tool" &>/dev/null; then
        echo "Installing $tool..."
        dnf install -y "$tool"
    fi
done

# Cleanup old workspace if exists
rm -rf "$WORKSPACE"
mkdir -p "$WORKSPACE"
cd "$WORKSPACE"

# 1. Extract base ISO structure
echo "Extracting ISO structure..."
xorriso -osirrox on -indev "/workspace/$INPUT_ISO_BASE" -extract / "$WORKSPACE/iso"

# 2. Extract original squashfs to get rootfs.img
# We need assets from inside the rootfs (like the background image)
echo "Extracting squashfs.img..."
mkdir -p "$WORKSPACE/sqfs-extract"
if [ -f "$WORKSPACE/iso/LiveOS/squashfs.img" ]; then
    unsquashfs -d "$WORKSPACE/sqfs-extract" "$WORKSPACE/iso/LiveOS/squashfs.img"
else
    echo "ERROR: squashfs.img not found at $WORKSPACE/iso/LiveOS/squashfs.img"
    exit 1
fi

# 3. Extract the background image from rootfs.img using debugfs (bypass mount)
echo "Extracting background image from rootfs.img using debugfs..."
ROOTFS_IMG="$WORKSPACE/sqfs-extract/LiveOS/rootfs.img"
BG_PATH="/usr/share/backgrounds/mac-bg.png"
if [ -f "$ROOTFS_IMG" ]; then
    debugfs -R "dump $BG_PATH $WORKSPACE/mac-bg.png" "$ROOTFS_IMG" || echo "Warning: Could not extract background image, using default."
else
    echo "Warning: rootfs.img not found, skipping background extraction."
fi

# 4. Copy kernel and initrd from isolinux (they are already on the ISO!)
echo "Copying kernel and initrd..."
mkdir -p "$WORKSPACE/iso/images"
if [ -f "$WORKSPACE/iso/isolinux/vmlinuz0" ]; then
    cp "$WORKSPACE/iso/isolinux/vmlinuz0" "$WORKSPACE/iso/images/vmlinuz"
    cp "$WORKSPACE/iso/isolinux/initrd0.img" "$WORKSPACE/iso/images/initrd.img"
else
    echo "ERROR: Could not find kernel/initrd in isolinux/"
    exit 1
fi

# 5. Prepare EFI bootloader files
echo "Downloading and preparing EFI bootloaders..."
mkdir -p "$WORKSPACE/efi_pkgs"
cd "$WORKSPACE/efi_pkgs"
dnf download -y grub2-efi-x64 shim-x64
for rpm in *.rpm; do rpm2cpio "$rpm" | cpio -idmv; done

# Copy EFI binaries to ISO structure
mkdir -p "$WORKSPACE/iso/EFI/BOOT"
# Find the actual paths in the extracted RPMs (Fedora paths can vary slightly)
GRUB_EFI=$(find . -name "grubx64.efi" | head -n 1)
SHIM_EFI=$(find . -name "shimx64.efi" | head -n 1)

if [ -f "$GRUB_EFI" ] && [ -f "$SHIM_EFI" ]; then
    cp "$GRUB_EFI" "$WORKSPACE/iso/EFI/BOOT/grubx64.efi"
    cp "$SHIM_EFI" "$WORKSPACE/iso/EFI/BOOT/BOOTX64.EFI"
else
    echo "ERROR: Could not find EFI binaries in downloaded packages."
    exit 1
fi

# Copy GRUB background if we found it
if [ -f "$WORKSPACE/mac-bg.png" ]; then
    cp "$WORKSPACE/mac-bg.png" "$WORKSPACE/iso/EFI/BOOT/grub-bg.png"
fi

# 6. Create GRUB configuration
echo "Creating grub.cfg..."
cat > "$WORKSPACE/iso/EFI/BOOT/grub.cfg" <<EOF
set default=0
set timeout=5

# Load video modules
insmod all_video
insmod png

# Theme colors
set menu_color_normal=white/black
set menu_color_highlight=black/light-gray

# Try to set background
if [ -f /EFI/BOOT/grub-bg.png ]; then
    background_image /EFI/BOOT/grub-bg.png
fi

menuentry 'Start Custom Os' --class fedora --class gnu-linux --class gnu --class os {
    linuxefi /images/vmlinuz root=live:CDLABEL=Custom-OS rootfstype=auto ro rd.live.image quiet rhgb rd.luks=0 rd.md=0 rd.dm=0
    initrdefi /images/initrd.img
}

menuentry 'Start Custom Os in basic graphics mode' --class fedora --class gnu-linux --class gnu --class os {
    linuxefi /images/vmlinuz root=live:CDLABEL=Custom-OS rootfstype=auto ro rd.live.image quiet rhgb rd.luks=0 rd.md=0 rd.dm=0 nomodeset
    initrdefi /images/initrd.img
}
EOF

# 7. Create EFI boot image (FAT16)
echo "Creating EFI boot image..."
dd if=/dev/zero of="$WORKSPACE/iso/isolinux/efiboot.img" bs=1M count=5
mkfs.vfat "$WORKSPACE/iso/isolinux/efiboot.img"
mmd -i "$WORKSPACE/iso/isolinux/efiboot.img" ::EFI
mmd -i "$WORKSPACE/iso/isolinux/efiboot.img" ::EFI/BOOT
mcopy -i "$WORKSPACE/iso/isolinux/efiboot.img" "$WORKSPACE/iso/EFI/BOOT/grubx64.efi" ::EFI/BOOT/
mcopy -i "$WORKSPACE/iso/isolinux/efiboot.img" "$WORKSPACE/iso/EFI/BOOT/BOOTX64.EFI" ::EFI/BOOT/
mcopy -i "$WORKSPACE/iso/isolinux/efiboot.img" "$WORKSPACE/iso/EFI/BOOT/grub.cfg" ::EFI/BOOT/

# 8. Repack ISO with xorriso
echo "Repacking ISO with xorrisofs..."
cd "$WORKSPACE/iso"

# Find isohdpfx.bin for hybrid MBR
ISOHDPFX="/usr/share/syslinux/isohdpfx.bin"
if [ ! -f "$ISOHDPFX" ]; then
    ISOHDPFX=$(find /usr -name "isohdpfx.bin" | head -n 1)
fi

xorrisofs -o "/workspace/$OUTPUT_ISO_BASE" \
    -A "Custom-OS" \
    -V "Custom-OS" \
    -volset "Custom-OS" \
    -rational-rock \
    -joliet \
    -joliet-long \
    -full-iso9660-filenames \
    -b isolinux/isolinux.bin \
    -c isolinux/boot.cat \
    -no-emul-boot \
    -boot-load-size 4 \
    -boot-info-table \
    -eltorito-alt-boot \
    -e isolinux/efiboot.img \
    -no-emul-boot \
    -isohybrid-mbr "$ISOHDPFX" \
    -isohybrid-gpt-basdat \
    -isohybrid-apm-hfsplus \
    -partition_offset 16 \
    .

echo "=== Repack complete! Created /workspace/$OUTPUT_ISO_BASE ==="

# Final Cleanup
echo "Cleaning up temporary files..."
rm -rf "$WORKSPACE/sqfs-extract"
rm -rf "$WORKSPACE/efi_pkgs"
