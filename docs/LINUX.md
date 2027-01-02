# The window on Linux

One source for both systems. What the Mac has in `window/menu.m`, `files/native_view.m` and `server/chats/vision.m` is
`window/elsewhere.c` on every other system, where each of those calls says "nothing here"; what such a system does have is
asked of MarrowKit's `native` in `window/desk.blood`. Windows is to come the same way.

| On the Mac | On Linux |
| --- | --- |
| The title bar with the lights over the page, its strip dragging the window | the desktop's own title bar, above the page |
| The menu bar | none; the command centre (Ctrl+K) has every item |
| ⌘, ⌃⌘, ⌃1 to ⌃6 | Ctrl, Ctrl+Alt+Shift, Alt+1 to Alt+6; the Mac's Control is the Super key there, which the desktop keeps |
| SF Symbols | the kit's own marks (`kit/marks_elsewhere.blood`); one with none is a dot |
| A right click's menu, a path's menu | written: the same rows, drawn in the window |
| Banners, the Dock's badge and bounce, dark, Reduce Motion, in front or behind | `native` |
| Open, Show in Finder, links, the Open panels | `native` (the desktop's portal, `xdg-open`) |
| The window's place and size, `final window frame` | `native`; the place only where X11 is |
| The Trash (`/usr/bin/trash`) | `gio trash`, where it is |
| Pictures read and drawn small (ImageIO) | written, over Blood's `image`: PNG, JPEG, GIF, WebP, BMP |
| Keys in the Keychain | the file way a server on Linux always had (`api_keys.c`): the server needs them where no desktop runs |
| The secret's own field, which no text of Final's holds | a covered field of `ui`'s, emptied as the key is kept |
| Final.app starts its own executable as the server | the server beside the window for other machines, put in `~/.final/bin` as on those: one a person, whichever window or machine came first |
| The login item that starts the server | left out |
| Dictation, the text in a picture, formulas typeset | left out |
| PDF, video, sound, 3D, pages and Quick Look in the window | left out: a chip, which opens in the system's app |
| Terminal, opened in a folder or on a machine | the first terminal found of a list (`machines/machine_list.blood`) |
| Files dropped on the window, files and pictures copied and pasted | `native`, where the window is X11's (GNOME, and any X11 desktop); under Wayland alone (KDE, Sway) nothing comes, but the paths of files as text |

An update is taken by the AppImage alone; a .deb is its system's to replace. It needs `updates.key` in `marrow.json`, which the
first `marrow release` makes on the owner's machine: without it a package is built and takes no update.
`release/linux_proof.sh` opens and updates both packages, as `gate.yml` does on each processor.
