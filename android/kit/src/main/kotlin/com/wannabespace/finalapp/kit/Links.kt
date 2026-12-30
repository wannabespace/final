package com.wannabespace.finalapp.kit

// What a reply names that the transcript links, as the Mac reads it: paths (lib/paths.blood), pull
// requests (lib/pr_link.blood) and the commits a turn's commands made (lib/commits.blood).

private val prTabs = setOf("files", "commits", "checks", "diffs")

/** How a link to a pull request reads (lib/pr_link.blood's pr_name): "owner/repo#42" for GitHub's and
 *  Bitbucket's, "group/repo!42" for GitLab's; "" for any other link. Nothing is fetched. */
fun prName(href: String): String {
    if (!href.startsWith("https://") && !href.startsWith("http://")) return ""
    val p = parts(href.substringAfter("://").substringBefore('?').substringBefore('#'), '/')
    if (p.size < 5) return ""
    val n = p.last()
    if (!digits(n) || n.startsWith("0")) {
        // A tab of it (/files, /commits) names the same pull request.
        return if (p.size >= 6 && n in prTabs) prName("https://" + p.dropLast(1).joinToString("/")) else ""
    }
    val kind = p[p.size - 2]
    if (kind == "merge_requests" && p.size >= 6 && p[p.size - 3] == "-") return p.subList(1, p.size - 3).joinToString("/") + "!" + n
    val known = (kind == "pull" && p[0] == "github.com") || (kind == "pull-requests" && p[0] == "bitbucket.org")
    return if (p.size == 5 && known) "${p[1]}/${p[2]}#$n" else ""
}

/** A place in text that may name a file or folder (lib/paths.blood's PathAt): characters [from] until
 *  [to] of the text, the path as written, and the line and column after it, 0 when none. */
data class PathAt(val from: Int, val to: Int, val path: String, val line: Int = 0, val col: Int = 0)

private const val BREAKS = " \t\n\r\"'`()[]{}<>,;|="
private const val TAILS = ".,:;!?*"

/** The places in [text] that may name a file or folder (path_spots), in order. */
fun pathSpots(text: String): List<PathAt> {
    val out = mutableListOf<PathAt>()
    var i = 0
    while (i < text.length) {
        while (i < text.length && text[i] in BREAKS) i += 1
        val start = i
        while (i < text.length && text[i] !in BREAKS) i += 1
        if (i > start) wordPath(text, start, i)?.let { out += it }
    }
    return out
}

private fun wordPath(c: String, at: Int, to: Int): PathAt? {
    var end = to
    while (end > at && c[end - 1] in TAILS) end -= 1
    // Stars around it are Markdown's emphasis; before it alone, a glob's.
    var from = at
    while (from < end && c[from] == '*') from += 1
    if (from > at && '*' !in c.substring(end, to)) return null
    if (end <= from) return null
    val (path, line, col) = splitLine(c.substring(from, end))
    val url = path.startsWith("file://")
    val named = if (url) fileURLPath(path) else path
    if (if (url) !named.startsWith("/") else !mayBePath(named)) return null
    return PathAt(from, end, named, line, col)
}

private val lineEnd = Regex("^(.+):([0-9]{1,7})$", RegexOption.DOT_MATCHES_ALL)

/** [word] without a :line or :line:column at its end, and those numbers (split_line). */
fun splitLine(word: String): Triple<String, Int, Int> {
    fun after(s: String): Pair<String, Int> {
        val (head, n) = lineEnd.find(s)?.destructured ?: return s to 0
        return if (n.toInt() == 0) s to 0 else head to n.toInt()
    }
    val (head, last) = after(word)
    if (last == 0) return Triple(word, 0, 0)
    val (head2, first) = after(head)
    return if (first > 0) Triple(head2, first, last) else Triple(head, last, 0)
}

/** Whether [p], read from prose, may name a file or folder (may_be_path). */
fun mayBePath(p: String): Boolean = when {
    p.isEmpty() || "//" in p || p.any { it in "*${"$"}\\@%#^&" } -> false
    p in setOf("/", "~", "~/", ".", "..", "./", "../") -> false
    p.startsWith("/") || p.startsWith("~/") || p.startsWith("./") || p.startsWith("../") -> true
    p[0] in "~-:" -> false
    else -> "/" in p || dotfile.matches(p) || hasExtension(p)
}

private val dotfile = Regex("\\.[A-Za-z][A-Za-z0-9._-]+")
private val extension = Regex(".+\\.[A-Za-z][A-Za-z0-9]{0,9}")

/** Whether the last part of [p] has a name and an extension that starts with a letter (has_extension). */
fun hasExtension(p: String): Boolean = extension.matches(p.substringAfterLast('/'))

/** Whether [p] names a place on another machine without being checked there (sure_path): it starts at
 *  / or ~/ and has an extension or a line after it. The phone is always elsewhere. */
fun surePath(p: PathAt): Boolean = (p.path.startsWith("/") || p.path.startsWith("~/")) && p.path.length > 2 && (p.line > 0 || hasExtension(p.path))

/** A file:// URL's path, its escapes read; "" for another host's (file_url_path). */
fun fileURLPath(url: String): String {
    val rest = url.removePrefix("file://").let { if (it.startsWith("localhost/")) it.drop(9) else it }
    return if (rest.startsWith("/")) unescapeURL(rest) else ""
}

/** What a linked path's address starts with in a reply: a tap on it asks what to do with it. */
private const val PATH_LINK = "finalpath://path?p="

/** The path and line of a linked path's address. */
fun linkedPath(url: String): Pair<String, Int>? {
    if (!url.startsWith(PATH_LINK)) return null
    val q = url.removePrefix(PATH_LINK)
    return unescapeURL(q.substringBefore("&l=")) to (q.substringAfter("&l=", "").toIntOrNull() ?: 0)
}

private fun pathLink(p: PathAt): String {
    val said = StringBuilder()
    for (b in p.path.toByteArray()) {
        val c = b.toInt() and 0xff
        if (c < 0x80 && (c.toChar().isLetterOrDigit() || c.toChar() in "/-._~:@!,;*'")) said.append(c.toChar()) else said.append("%%%02X".format(c))
    }
    return PATH_LINK + said + if (p.line > 0) "&l=${p.line}" else ""
}

/** A reply's Markdown with what the Mac links linked (link_parts and the autolinks of
 *  lib/markdown.blood): a path that is surely one, as written, to its own address; a bare web address
 *  to itself, named as its pull request when it is one (pr_name). Fenced code keeps its text; an
 *  inline code span that is a path alone is linked whole; links already written and autolinks stay
 *  as they are. */
fun linkReply(md: String): String {
    var fence = false
    return md.split('\n').joinToString("\n") { line ->
        val t = line.trim()
        if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; line } else if (fence) line else linkLine(line)
    }
}

/** Pieces kept as they are: code spans, written links and images, autolinks. */
private val kept = Regex("(`+)[^`]*?\\1|!?\\[[^\\]]*\\]\\([^)]*\\)|<[a-z]+:[^>]*>")

private fun linkLine(line: String): String {
    if ('/' !in line && '.' !in line) return line
    val out = StringBuilder()
    var at = 0
    for (m in kept.findAll(line)) {
        out.append(linkProse(line.substring(at, m.range.first)))
        val piece = m.value
        val inner = piece.trim('`')
        val p = if (piece.startsWith("`") && !piece.startsWith("``")) pathSpots(inner).firstOrNull() else null
        out.append(if (p != null && p.from == 0 && p.to == inner.length && surePath(p)) "[$piece](${pathLink(p)})" else piece)
        at = m.range.last + 1
    }
    return out.append(linkProse(line.substring(at))).toString()
}

private class Span(val from: Int, val to: Int, val link: String)

private fun linkProse(s: String): String {
    // Bare web addresses, their closing punctuation left out, then paths surely ones (never a web
    // address: may_be_path refuses one), in order.
    val spans = mutableListOf<Span>()
    var i = 0
    while (i < s.length) {
        if ((i == 0 || s[i - 1] in BREAKS) && (s.startsWith("http://", i) || s.startsWith("https://", i))) {
            var e = i
            while (e < s.length && !s[e].isWhitespace() && s[e] !in "<>`") e += 1
            while (e > i && s[e - 1] in ".,:;!?)]\"'") e -= 1
            val url = s.substring(i, e)
            spans += Span(i, e, "[${prName(url).ifEmpty { url }}]($url)")
            i = maxOf(e, i + 1)
        } else i += 1
    }
    for (p in pathSpots(s)) if (surePath(p) && spans.none { p.from < it.to && p.to > it.from }) {
        spans += Span(p.from, p.to, "[${s.substring(p.from, p.to)}](${pathLink(p)})")
    }
    val out = StringBuilder()
    var last = 0
    for (span in spans.sortedBy { it.from }) {
        out.append(s, last, span.from).append(span.link)
        last = span.to
    }
    return out.append(s.substring(last)).toString()
}

/** A commit a command said it made (lib/commits.blood's Commit). */
data class Commit(val hash: String, val subject: String)

private val made = Regex("^\\[([^ \\]]+)((?: [^ \\]]+)*) ([0-9a-f]{7,40})\\] (.*)$")

/** The commits [output] says were made, in its order, each once (commits_said): the lines git commit,
 *  cherry-pick and revert print ("[main 3f2a1bc] Fix the parser"). */
fun commitsSaid(output: String): List<Commit> = output.split('\n').mapNotNull { raw ->
    val (first, middle, hash, subject) = made.find(raw.trimEnd())?.destructured ?: return@mapNotNull null
    val named = parts(middle, ' ').all { it == "(root-commit)" || (it == "HEAD" && first == "detached") }
    if (named && subject.isNotBlank()) Commit(hash, subject.trim()) else null
}.distinctBy { it.hash }

/** The commits a turn's commands said they made (chat/turn_footer.blood's turn_commits): in a git
 *  command's output, in their order, each once. */
fun turnCommits(items: List<Item>): List<Commit> =
    items.filter { it.kind == Kind.Tool && "git" in it.detail }.flatMap { commitsSaid(it.output) }.distinctBy { it.hash }
