#!/bin/bash
# what an update did, sent back to the host (iso-test.py update)
{
    cat ~/.config/quickshell/mangrove/VERSION
    ls -l /usr/local/bin/mangrove-update
    mangrove-update check | head -c 200; echo
    ls ~/.config/btop/themes; grep color_theme ~/.config/btop/btop.conf
    ls ~/.local/state/mangrove/backups
    tail -n 30 ~/.local/state/mangrove/install.log
    pgrep -a qs
    qs -c mangrove log 2>/dev/null | grep -iE "error|warn" | head -20
} 2>&1 | curl -s -T - http://10.0.2.2:8123/shot/update.txt
