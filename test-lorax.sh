#!/bin/bash
IMAGE_NAME="fedora-builder:latest"
docker run --rm --privileged -v "$(pwd):/workspace" "$IMAGE_NAME" \
  livemedia-creator \
  --make-iso \
  --iso-only \
  --iso-name=Custom-Fedora-UEFI.iso \
  --ks=/workspace/custom-os.ks \
  --project="Custom Fedora" \
  --releasever=39 \
  --volid="Custom-Fedora" \
  --macboot \
  --tmp=/workspace/tmp \
  --resultdir=/workspace/out
