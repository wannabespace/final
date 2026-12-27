# snap

One frame of a Blood `ui` view as static HTML: for a docs site, a gallery, a crawler, an
email, or a server's answer. The same draw function that draws your window draws the page.

**What it is not.** There is no hydration. The page is inert: no events, no scripts, no
buttons that press. A `ui` view is laid out and painted by `ui`'s own engine, so there is
nothing for a browser to resume. For the app itself in a browser, use `ui.web`. `snap` is
the static half: SSG is `snap.site` at build time, SSR is `snap.fragment` in a request
handler, and both are the same function of state, size and theme.

```blood
@derive(Eq, Show, Copy)
priv enum Site { Home, Docs }

impl route.Route for Site {
    fn path(r: Site) -> str {
        match r {
            .Home => "/",
            .Docs => "/docs",
        }
    }

    fn parse(at: route.Location) -> Option<Site> {
        let segs = at.segments()
        if segs.is_empty() { return .Some(.Home) }
        if segs.len() == 1 && segs[0] == "docs" { return .Some(.Docs) }
        .None
    }
}

@derive(Copy, Eq) priv enum Never { Nothing }

priv fn draw(at: Site, mut v: ui.View<Never>) {
    let page = v.style(ui.Style { bg: .Some(ui.Color.srgb(250u8, 250u8, 250u8, 1.0)), pad: ui.Insets.all(24.0) })
    let ink = v.style(ui.Style { color: .Some(ui.Color.srgb(20u8, 20u8, 20u8, 1.0)) })
    v.col("page", ui.Box { h: .Fill, gap: 12.0, style: page }) { mut v =>
        v.text("title", if at == Site.Home { "Welcome" } else { "Docs" }, ink)
    }
}

priv fn render(at: Site) -> html.Html {
    let scene = still(at, 800.0, 600.0, mono_text(), draw)
    page(scene, Options { title: if at == Site.Home { "Welcome" } else { "Docs" }, theme: ui.tokens.Theme.Light, font: MONO, crop: true })
}

test "the README's site" {
    provide { std.sys.MemFs } {
        let files = site([Site.Home, Site.Docs], "dist", render)?
        assert files == ["dist/index.html", "dist/docs/index.html"]
        let docs = std.sys.Fs.read_text("dist/docs/index.html")?
        assert docs.contains("<title>Docs</title>") && docs.contains(">Docs</div>") && docs.contains("color-scheme:light")
        assert audit(still(Site.Home, 800.0, 600.0, mono_text(), draw), Options {}).is_empty()
    }
}
```

## What it gives

- `still(state, w, h, text, draw)`: a headless scene with `draw` run to a settled frame.
- `page(scene, options)`: a whole document. `fragment(scene, options)`: a piece for a page
  of your own. `page_pair(dark, light, options)`: both themes, the reader's system picking.
- `site(routes, dir, render)`: a file a route, `<dir>/<path>/index.html`. Every address is
  checked first; none can name a file outside `dir` (`file_of`), and a route that cannot be
  placed fails the site before anything is written: a malformed address, the file of another
  route (names that differ only in case are one, as on a Mac's disk), or a symbolic link among
  the folders on its way. `dir` itself may be a link.
- `audit(scene, options)`: what the page cannot show as the window does, a line a kind.
  Empty means nothing it knows of is missing. Assert it in a test.

## What is drawn

Boxes with their fills, radii, borders, shadows and gradients; text, escaped, in its size,
weight, ink and place; lines, curves, arcs, dashes and triangles as inline SVG; clips; opacity;
scale; overlays over everything else, in the order the GPU paints.

## Limits

Where a test shows what is drawn, it is named.

- **Text is set by the browser.** Boxes were measured by the text system you stepped the
  scene with; the browser uses its own font. For an exact fit, step with `snap.mono_text()`
  and set `font: snap.MONO`, or step with your web font's metrics. (Tests "mono_text measures
  as a page set in MONO does", "text that wraps keeps its box and wraps on the page".)
- **See-through inks are written for one paper.** `ui` blends in linear light and a browser in
  sRGB, so an alpha is changed to look as the window's does on `Options.paper`: black for the dark
  theme and white for the light one when it is not given. Over another colour it is a little off;
  leave it out with `page_pair`, whose two themes share it. (Test "a see-through ink shows in a
  browser as the window shows it".)
- **Icons and images need you.** A frame holds an icon's name and an image's number. Give
  `Options.icons` (SVG path data) and `Options.images` (an address and alt text); without
  them their places are left empty, labelled, and named by `audit`. ("an icon and an image
  with nothing given are labelled places".)
- **The page is the viewport.** What lies outside it is not written. For a long page, step
  the scene as tall as its content, or taller with `crop: true`. ("a long page holds only
  what its viewport shows, a tall one all of it", "cropping ends the page at the lowest thing
  painted".)
- **Not drawn as the window draws them:** glass, vibrancy, frost and custom materials (a flat
  fill or nothing), a glow (a plain round fade), a shaded triangle (flat), a pulse's soft
  tail (sharp), a part of an image (whole), a gradient's inner rim (missing), rotation
  (upright), a scroll's faded edge (sharp). `audit` names each. ("glass is its flat fill, and
  said", "triangles are polygons, a shaded one flat and said", "vibrancy is nothing, frost and
  a material are flat, and each is said", "a turned box and a faded scroll are said".)
- **Drawn otherwise, not named by `audit` and not tested:** squircle corners are round, letter
  spacing and equal-width digits asked of a font are left out, a subtree that fades as one
  layer (`group_opacity`) fades part by part, a slice of a stroke is exact to a hundredth of
  its length, and motion is one frame.
- **No browser is in the tests.** They read the HTML as text. How close a shadow's blur, a glow
  or a line of text comes to the window is for your eye.
- **Accessibility is a document's, not an app's.** The page has a language, a title, real
  text in reading order and labelled images. It has no headings, buttons or landmarks: every
  text is a plain block ("faces are classes, sizes and inks are the run's": a button is its
  label). A page people must navigate needs real HTML.
- **File names.** `site` does not see that two spellings of one letter ("é" as one character or
  two) are one name on a Mac, nor Windows' own rules (a trailing dot dropped, `NUL` and its
  like). A link put in the way while `site` runs is not seen either. It removes nothing: clear
  the folder yourself to drop old pages. ("the limits of names: two spellings of one letter,
  and Windows' own".)
- **It reads what `ui` does not promise:** the frame it laid out (`Scene.slab`) and the buffers it
  makes for the GPU (`ui.engine.encode_gpu`, their flags and bands), all in `page.blood`. An
  upgrade of Blood that changes how a frame is painted breaks that file, and its tests say so.
- **One width.** A page is one viewport's frame; make another for another width.

## Safety

Everything your view drew is escaped. `Options` that land in CSS or SVG (a font list, an
icon's path) are checked against a whitelist and dropped when they are anything else; an image
address must pass `html.is_safe_url` (relative, `http`, `https`; never `javascript:` or
`data:`), and one on another host is loaded from there by whoever opens the page. The page holds
no script. Tests give hostile text to every one of these and read the page back tag by tag ("no
word of a view leaves its element or its attribute", "no option leaves its element, its
attribute or its rule").
