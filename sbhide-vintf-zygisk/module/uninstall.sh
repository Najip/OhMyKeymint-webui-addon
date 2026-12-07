#!/system/bin/sh
# Nothing persistent to undo: the bind-mounts live only inside target app namespaces and disappear when those
# apps restart. A reboot clears everything this module did.
exit 0
