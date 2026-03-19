import sys

with open('/tmp/new_wallpaper.b64', 'r') as f:
    new_bg = f.read().strip()

with open('custom-os.ks', 'r') as f:
    lines = f.readlines()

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

with open('custom-os.ks', 'w') as f:
    f.writelines(out_lines)

print("Patching complete!")
