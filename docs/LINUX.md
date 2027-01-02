# Final on Linux and on Windows

One source for both systems. What the Mac has in `window/menu.m`, `files/native_view.m` and `server/chats/vision.m` is
`window/elsewhere.c` on every other system, where each of those calls says "nothing here"; what such a system does have is
asked of MarrowKit's `native` in `window/desk.blood`. Windows goes the same way, with the differences below.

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

## On Windows

Windows 10 22H2 or newer, x64, with [Git for Windows](https://gitforwindows.org): its shell and tools run Final's scripts, as they
run Claude Code's commands. `ssh` and `curl` are Windows' own. Without Git the window opens and chats on other machines do not.

| On Linux | On Windows |
| --- | --- |
| `/bin/sh -c`, `/usr/bin/env`, a tool by its name | read by `lib/on_windows.blood` just before a command starts: a script goes to Git's shell by its environment, which loses no quote, and npm's `.cmd` is the program it starts, so nothing goes through `cmd.exe` |
| `/home/me/x`, `PATH` with `:` | `C:/Users/me/x` everywhere, a `PATH` inside Final as Git's shell has it (`/c/a:/d/b`) |
| The server's socket | the same kind of socket, in `~/.final`, by Winsock (`server/windows.c`): its folder is the person's alone by Windows' own rights |
| A command's process group | a job of Windows: an agent stopped, or the server gone, ends everything it started, a dev server too. So nothing outlives its agent, and what a command left running is not listed in the window (`final status` lists it) |
| Keys in files only the person reads | each encrypted by Windows for the person (DPAPI), in `~/.final/keys` |
| The store's write-ahead log | its rollback journal: Blood's SQLite shares no log between programs there |
| A symlink to what every sign-in shares | a junction, and a file's a second name of it: Grok's settings, made after a second sign-in, are not shared with it |
| `final mcp login` takes the address pasted into the terminal | the browser alone answers: Blood has no read there that waits only a while |
| The terminal client is woken by the server | it looks 20 times a second, for the same reason |
| `gio trash` | the Recycle Bin, by `final --recycle` |
| The server of a package, put in `~/.final/bin` | the same, `final.exe`; a later one moves the one that runs aside first |
| A phone or another computer let in here | left out: Windows lets nobody in over ssh as it comes. Both reach the other machines |

It installs for the person alone and updates itself. No certificate signs it, so SmartScreen warns of its installer.
`release/windows_proof.ps1` installs, opens, updates and removes it, as `gate.yml` does.
