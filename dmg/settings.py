# dmgbuild Finder layout in points.
from pathlib import Path

root = Path(defines["stage"])
app = root / "Grain.app"
format = "ULMO"
filesystem = "HFS+"
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(root / "Volume.icns")
background = str(root / "install.png")
window_rect = ((220, 156), (620, 374))
icon_locations = {"Grain.app": (148, 184), "Applications": (472, 184)}
icon_size = 112
text_size = 14
# Leave the extension preference to Finder. SetFile on the app adds
# com.apple.FinderInfo, which breaks strict signature verification after copy.
show_icon_preview = True
default_view = "icon-view"
show_toolbar = show_status_bar = show_sidebar = show_pathbar = False
