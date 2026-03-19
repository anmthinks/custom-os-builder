FROM --platform=linux/amd64 fedora:39
RUN dnf update -y && \
    dnf install -y livecd-tools lorax xorriso squashfs-tools dosfstools mtools \
        dnf-plugins-core cpio && \
    dnf clean all

# Create workspace directory
WORKDIR /workspace
RUN dnf install -y git && \
    git clone --branch f39 https://pagure.io/fedora-kickstarts.git /usr/share/spin-kickstarts
CMD ["/bin/bash"]
