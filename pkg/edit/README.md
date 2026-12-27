# edit

The model of a text editor for Blood: its text, its caret and selection, and its undo history,
over `ui.doc` alone. It has no view and opens no window, so a server can keep a draft in it.

```blood
test "the README's draft" {
    let e = Editor {}
    e.insert("make it bold")
    e.sel = ui.doc.Selection { anchor: 8, caret: 12 }
    e.wrap("**")
    assert e.text == "make it **bold**" && e.selected() == "bold"
    // Undo is the document's: `landed` takes its result into the editor.
    if e.doc.apply(e.doc.rev(), .Undo) is .Some(d) { e.landed(d) }
    assert e.text == "make it bold"
}
```

- `set` starts over with a text and no history; `replace` and `insert` edit; `wrap` puts a mark on
  both sides of the selection, or takes it off when it is there; `span` and `selected` read the
  selection.
- Positions are byte offsets into `text`. Give them on a character's boundary.

Not here: keys, the pointer, the clipboard, measuring and drawing, which are `prim`'s
(`prim.edit_apply` and `prim.draw_editor`); rich text.
