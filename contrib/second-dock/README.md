# A dock on each monitor

Two independent docks instead of one that follows the pointer. The second one
runs only while a second monitor is connected.

```sh
sudo install -m755 plank-second-dock /usr/local/bin/
install -Dm644 plank-second-dock.desktop ~/.config/autostart/plank-second-dock.desktop
```

Keep the main dock on its monitor, then log out and in:

```sh
gsettings set net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/ active-display false
```

Each dock has its own icons and preferences (Ctrl + right click on the dock).
Needs X11, Python 3 and PyGObject.
