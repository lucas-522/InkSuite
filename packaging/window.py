"""Finder window layout read by dmgbuild. Paths are provided by make dmg."""
from pathlib import Path

stage = Path(defines["stage"])
format = "UDZO"
filesystem = "HFS+"
size = "870m"
files = [str(stage / "InkSuite")]
symlinks = {"Applications": "/Applications"}
background = str(stage / "Install.png")
icon = str(stage / "InkSuite" / "InkTeX.app" / "Contents" / "Resources" / "AppIcon.icns")
window_rect = ((170, 145), (660, 410))
default_view = "icon-view"
icon_size = 98
text_size = 14
icon_locations = {"InkSuite": (158, 199), "Applications": (502, 199)}
show_toolbar = False
show_sidebar = False
show_status_bar = False
show_pathbar = False
