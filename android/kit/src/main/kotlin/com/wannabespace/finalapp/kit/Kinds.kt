package com.wannabespace.finalapp.kit

import java.util.Locale

/** The kinds of file a reply shows (ShownKind in lib/kinds.blood), read from a name's extension, else
 *  from its first bytes. */
enum class ShownKind { Image, Pdf, Video, Audio, Web, Table, Text, Model, Doc, Folder, Other }

private val KINDS = mapOf(
    ShownKind.Image to "png jpg jpeg gif webp heic heif tif tiff bmp svg ico",
    ShownKind.Pdf to "pdf",
    ShownKind.Video to "mp4 mov m4v webm mkv avi",
    ShownKind.Audio to "mp3 m4a wav aiff aif flac ogg aac",
    ShownKind.Web to "html htm xhtml",
    ShownKind.Table to "csv tsv",
    ShownKind.Text to "md markdown txt log json jsonl yaml yml toml xml ini conf py js ts tsx jsx rs go c h m swift rb sh css sql blood java kt",
    ShownKind.Model to "usdz usd usda usdc reality obj stl dae ply",
    ShownKind.Doc to "doc docx xls xlsx ppt pptx pages numbers key rtf rtfd odt ods odp epub ttf otf ttc sketch",
    ShownKind.Other to "zip gz tgz bz2 xz tar 7z rar dmg pkg iso app exe bin dylib so o a class jar wasm sqlite db webloc inetloc webarchive",
).flatMap { (k, exts) -> exts.split(' ').map { it to k } }.toMap()

/** The kind a file's extension says, if it says one (kind_by_ext). */
fun kindByExt(name: String): ShownKind? = KINDS[name.trim().substringAfterLast('/').substringAfterLast('.', "").lowercase(Locale.ROOT)]

/** The kind a file's first bytes say, if they say one (kind_by_head). */
fun kindByHead(head: ByteArray): ShownKind? {
    val s = String(head, Charsets.ISO_8859_1)
    fun at(i: Int, vararg sigs: String) = sigs.any { s.startsWith(it, i) }
    val text = s.trim().lowercase(Locale.ROOT)
    return when {
        at(0, "%PDF") -> ShownKind.Pdf
        at(0, "\u0089PNG", "\u00ff\u00d8\u00ff", "GIF8") || (at(0, "RIFF") && at(8, "WEBP")) -> ShownKind.Image
        // An ISO media file: HEIC and AVIF are pictures, the rest video.
        at(4, "ftyp") -> if (at(8, "heic", "heix", "mif1", "avif")) ShownKind.Image else ShownKind.Video
        at(0, "ID3", "fLaC", "OggS") -> ShownKind.Audio
        at(0, "PK\u0003\u0004") -> ShownKind.Other
        text.startsWith("<svg") || (text.startsWith("<?xml") && "<svg" in text) -> ShownKind.Image
        text.startsWith("<!doctype html") || text.startsWith("<html") -> ShownKind.Web
        else -> null
    }
}

/** Whether a kind is read for what it holds (a table's rows, a text's lines), of which only its head is
 *  fetched (read_inline). */
fun readInline(k: ShownKind): Boolean = k == ShownKind.Table || k == ShownKind.Text

/** The most of a table or a text fetched to show it (SHOW_HEAD). */
const val SHOW_HEAD = 262_144

/** A kind in a word or two (kind_words). */
fun kindWords(k: ShownKind): String = when (k) {
    ShownKind.Image -> "Image"
    ShownKind.Pdf -> "PDF"
    ShownKind.Video -> "Video"
    ShownKind.Audio -> "Audio"
    ShownKind.Web -> "Web page"
    ShownKind.Table -> "Table"
    ShownKind.Text -> "Text"
    ShownKind.Model -> "3D model"
    ShownKind.Doc -> "Document"
    ShownKind.Folder -> "Folder"
    ShownKind.Other -> "File"
}

/** A size as the window says it (size_words in bots/bots.blood): "812 bytes", "4 KB", "1.2 MB". */
fun sizeWords(b: Long): String {
    if (b < 1024) return "$b ${if (b == 1L) "byte" else "bytes"}"
    if (b < 1024 * 1024) return "${(b + 512) / 1024} KB"
    val tenths = (b * 10 + 512 * 1024) / (1024 * 1024)
    return "${tenths / 10}.${tenths % 10} MB"
}

/** The line under a shown file: its kind, then a folder's items or its size (shown_detail). */
fun shownDetail(k: ShownKind, bytes: Long, items: Int = 0): String =
    kindWords(k) + " · " + if (k == ShownKind.Folder) "$items ${if (items == 1) "item" else "items"}" else sizeWords(bytes)
