# -*- coding: utf-8 -*-
# Aksara OS: apply the desktop chosen on the packagechooser page.
# All four desktops ship inside the ISO, so nothing needs the network:
# the unchosen ones are removed and the default session is set.
import libcalamares
from libcalamares.utils import target_env_call, warning, debug

VALID = ("niri", "i3", "xfce", "cinnamon")


def pretty_name():
    return "Applying desktop selection"


def run():
    raw = libcalamares.globalstorage.value("packagechooser_desktop")
    if isinstance(raw, (list, tuple)):
        raw = raw[0] if raw else ""
    choice = str(raw or "").replace(";", ",").split(",")[0].strip()
    if choice not in VALID:
        warning("aksaradesktop: unknown choice %r, using niri" % choice)
        choice = "niri"
    debug("aksaradesktop: choice = " + choice)
    rc = target_env_call(["/usr/local/sbin/aksara-apply-desktop", choice])
    if rc != 0:
        warning("aksaradesktop: apply script returned %s (installation continues)" % rc)
    return None
