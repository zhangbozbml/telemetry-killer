#!/system/bin/sh
# Telemetry Killer v2.4.1 installer permissions.
# KernelSU/Magisk source this file during module installation.

ui_print "- Telemetry Killer v2.4.1 safety patch"
ui_print "- Default mode remains read-only/adaptive; no packages are disabled automatically."

set_perm_recursive "$MODPATH" 0 0 0755 0644
for script in "$MODPATH"/*.sh; do
    [ -f "$script" ] && set_perm "$script" 0 0 0755
done
[ -f "$MODPATH/webroot/index.html" ] && set_perm "$MODPATH/webroot/index.html" 0 0 0644
