<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/lockup-white.svg">
    <img src="assets/brand/lockup.svg" alt="Final" height="60">
  </picture>
</p>

<p align="center">One calm Mac window for Claude Code, Codex, Antigravity and Grok.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/screenshot-dark.png">
    <img src="assets/brand/screenshot-light.png" alt="A chat in Final" width="840">
  </picture>
</p>

<p align="center">
  <a href="https://dl.marrowkit.com/d/wannabespace/final/latest/mac-arm64/dmg"><b>Download for Mac</b></a>
  &nbsp;·&nbsp; <a href="https://final.marrowkit.com">Website</a>
  &nbsp;·&nbsp; <a href="docs/GUIDE.md">Guide</a>
</p>

Bring the CLIs you already use and sign in to. Final gives every one of them the same chat, keeps it going when you close the window, and follows it to your other machines and into your terminal.

The model gets a shell and decides the rest, in the spirit of [Freehand](https://github.com/microsoft/FreeHand).

Needs macOS 15 and Apple silicon.

## Build it

Final is written in [Blood](https://github.com/anomalyco/blood).

```sh
sh .github/install-blood.sh
blood run -- ~/some/project
```

Curious how it works? Start with [the map of the source](docs/MAP.md).

[MIT](LICENSE), with [thanks to others](THIRD_PARTY_NOTICES.md).
