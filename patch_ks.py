import sys

with open('custom-os.ks', 'r') as f:
    lines = f.readlines()

with open('/tmp/new_wallpaper.b64', 'r') as f:
    new_bg = f.read().strip()

with open('/tmp/blank_watermark.b64', 'r') as f:
    blank_watermark = f.read().strip()

out_lines = []
in_base64_block = False

for line in lines:
    if line.startswith('cat << "__EOF__" | base64 -d > /usr/share/backgrounds/mac-bg.png'):
        out_lines.append(line)
        out_lines.append(new_bg + '\n')
        in_base64_block = True
    elif in_base64_block and line.startswith('__EOF__'):
        out_lines.append(line)
        in_base64_block = False
    elif not in_base64_block:
        out_lines.append(line)

# Now find the Plymouth watermark section
final_lines = []
skip_next = False
for line in out_lines:
    if skip_next:
        if "fi" in line:
            skip_next = False
        continue

    if "if [ -f /usr/share/plymouth/themes/spinner/watermark.png ]; then" in line:
        final_lines.append("if [ -f /usr/share/plymouth/themes/spinner/watermark.png ]; then\n")
        final_lines.append(f'    echo "{blank_watermark}" | base64 -d > /usr/share/plymouth/themes/spinner/watermark.png\n')
        final_lines.append("fi\n")
        skip_next = True
    else:
        final_lines.append(line)

# Add usbguard presentdevicepolicy fix at the end of post
post_end_idx = 0
for i, line in enumerate(final_lines):
    if line.startswith('%end'):
        post_end_idx = i

# Find the end of the post section. Note there are multiple %end. We want the one after %post.
in_post = False
for i, line in enumerate(final_lines):
    if line.startswith('%post'):
        in_post = True
    if in_post and line.startswith('%end'):
        # Insert before %end
        final_lines.insert(i, "sed -i 's/^PresentDevicePolicy=.*$/PresentDevicePolicy=allow/' /etc/usbguard/usbguard-daemon.conf || True\n")
        final_lines.insert(i, "# Fix VMware mouse freeze by allowing currently present devices in USBGuard\n")
        break

with open('custom-os.ks', 'w') as f:
    f.writelines(final_lines)

