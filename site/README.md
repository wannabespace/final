# final.marrowkit.com

Three pages of plain HTML, one stylesheet and the front page's stage, built to static files.

```sh
pnpm install
pnpm dev        # or: pnpm build, then pnpm preview
```

`look/look.css` is the look MarrowKit's sites share, copied from MarrowKit's `site/look` at 5fd0bb1 (with the copy button's line that was not yet committed there). Two things differ here: Tailwind reads this folder's pages, and the fonts are not the `geist` package's but cut ones in `public/fonts`. Of its components only what three static pages need was taken, as HTML: the bar, the button, the foot and the marks. No menu, sheet or theme button, so no script of theirs.

[How it is made and published](../docs/SITE.md)
