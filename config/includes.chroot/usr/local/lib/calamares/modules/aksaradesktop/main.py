# -*- coding: utf-8 -*-
# Aksara OS: apply the desktops chosen on the packagechooser page (one or more).
# All four desktops ship inside the ISO, so nothing needs the network: the unchosen
# ones are removed (XFCE always stays) and the first chosen one becomes the default.
import libcalamares
from libcalamares.utils import target_env_call, warning, debug

VALID = ("niri", "i3", "xfce", "cinnamon")


def pretty_name():
    return "Applying desktop selection"


def run():
    raw = libcalamares.globalstorage.value("packagechooser_desktop")
    if isinstance(raw, (list, tuple)):
        raw = ",".join(str(r) for r in raw)
    picked = [c.strip() for c in str(raw or "").replace(";", ",").split(",")]
    order = ("niri", "i3", "cinnamon", "xfce")          # the first chosen is the default
    chosen = [c for c in order if c in picked]
    if not chosen:
        warning("aksaradesktop: no known choice in %r, using niri" % raw)
        chosen = ["niri"]
    debug("aksaradesktop: chosen = " + " ".join(chosen))
    rc = target_env_call(["/usr/local/sbin/aksara-apply-desktop"] + chosen)
    if rc != 0:
        warning("aksaradesktop: apply script returned %s (installation continues)" % rc)
    return None
