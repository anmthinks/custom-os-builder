#!/bin/bash
set -e

# Configuration
IMAGE_NAME="fedora-builder"
ISO_NAME="custom-fedora-live.iso"

echo "Building Docker environment (x86_64)..."
docker build --platform linux/amd64 -t "$IMAGE_NAME" .

echo "Running ISO creation process inside Docker (x86_64)..."
if [ -f "Custom-OS.iso" ]; then
    echo "Found existing Custom-OS.iso, skipping creation phase."
else
    # Ensure the current directory is mounted
    # Running privileged is required because livecd-tools uses loop devices to create images
    docker run --rm --privileged --platform linux/amd64 -v "$(pwd):/workspace" "$IMAGE_NAME" \
        livecd-creator --verbose \
        --config=/workspace/custom-os.ks \
        --fslabel=Custom-OS \
        --cache=/workspace/cache
fi

echo "Checking for ISO and repacking with x86_64 EFI bootloader..."

# Clean up Docker disk space from the build phase
echo "Cleaning up Docker disk space before repack..."
docker builder prune -f 2>/dev/null || true

if [ -f "Custom-OS.iso" ]; then
    docker run --rm --privileged --platform linux/amd64 -v "$(pwd):/workspace" "$IMAGE_NAME" \
        bash /workspace/repack-iso.sh /workspace/Custom-OS.iso /workspace/Custom-OS-EFI.iso
else
    echo "ERROR: Custom-OS.iso was not created successfully."
    exit 1
fi

echo "Build complete. If successful, your bootable EFI ISO should be Custom-OS-EFI.iso."
