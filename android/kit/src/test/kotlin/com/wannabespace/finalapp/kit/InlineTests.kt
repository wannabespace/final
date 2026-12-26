package com.wannabespace.finalapp.kit

import kotlin.test.Test
import kotlin.test.assertEquals

/** Inline Markdown, which the iPhone's Foundation reads and Android's port reads itself. */
class InlineTests {
    private fun said(md: String): String = parseInline(md).joinToString("|") {
        (if (it.strong) "b" else "") + (if (it.emphasis) "i" else "") + (if (it.struck) "s" else "") + (if (it.code) "c" else "") + ":" + it.text + if (it.link.isEmpty()) "" else "@" + it.link
    }

    @Test fun styles() {
        assertEquals(":a |b:b|: c", said("a **b** c"))
        assertEquals("i:a |bi:b|i: c", said("*a **b** c*"))
        assertEquals("b:a |bi:b", said("**a *b***"))
        assertEquals("bi:a", said("***a***"))
        assertEquals("s:old|: new", said("~~old~~ new"))
    }

    @Test fun marksThatStay() {
        assertEquals(":2 * 3 * 4", said("2 * 3 * 4"))
        assertEquals(":snake_case_name", said("snake_case_name"))
        assertEquals(":a ** b and *c", said("a ** b and *c"))
        assertEquals(":*a*", said("\\*a\\*"))
        assertEquals(":a [b] c", said("a [b] c"))
    }

    @Test fun codeAndLinks() {
        assertEquals("c:**a**|: b", said("`**a**` b"))
        assertEquals("c:a`b", said("`` a`b ``"))
        assertEquals(":see |:the docs@https://x.dev/a_(b)|:.", said("see [the docs](https://x.dev/a_(b) \"t\")."))
        assertEquals("c:app.kt@finalpath://path?p=app.kt", said("[`app.kt`](finalpath://path?p=app.kt)"))
        assertEquals(":https://x.dev@https://x.dev", said("<https://x.dev>"))
    }
}
