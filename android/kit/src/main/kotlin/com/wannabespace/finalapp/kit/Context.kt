package com.wannabespace.finalapp.kit

/** One part of what fills the context: what it is, a word on its kind, and its tokens. */
data class Share(val label: String, val note: String = "", val tokens: Long)

val contextParts = listOf("Your messages", "Replies", "Reasoning", "Commands", "Command output")

/** A rough token count: four bytes a token, about 1.6K an image. */
fun estimate(text: String, images: Int): Long = ((text.bytes + 3) / 4 + images * 1600).toLong()

internal val Item.weights: List<Long>
    get() {
        val w = MutableList(5) { 0L }
        when (kind) {
            Kind.User -> w[0] = estimate(text, images.size)
            Kind.Assistant -> w[1] = estimate(text, 0)
            Kind.Thinking -> w[2] = estimate(text, 0)
            Kind.Tool -> {
                w[3] = estimate(detail.ifEmpty { input }, 0) + estimate(text, 0)
                w[4] = estimate(output, 0)
            }
            else -> {}
        }
        return w
    }

private class Scale(val fixed: Long, val rest: Long, val total: Long)

private val Chat.scale: Scale
    get() {
        val sums = items.map { it.weights.sum() }
        val first = sums.take(meter.baseAt).sum()
        val fixed = minOf(meter.context, if (meter.base > first) meter.base - first else 0L)
        return Scale(fixed, meter.context - fixed, sums.sum())
    }

/** What fills the context, part by part, adding up to it; none before it is known. */
val Chat.contextShares: List<Share>
    get() {
        if (meter.context <= 0) return emptyList()
        val s = scale
        val sums = MutableList(5) { 0L }
        for (it in items) it.weights.forEachIndexed { p, w -> sums[p] += w }
        val out = mutableListOf(Share("System prompt and tool", tokens = s.fixed))
        var given = 0L
        for (p in 0 until 5) if (sums[p] > 0 && s.total > 0) {
            val n = sums[p] * s.rest / s.total
            given += n
            out += Share(contextParts[p], tokens = n)
        }
        if (out.size > 1) out[out.lastIndex] = out.last().let { it.copy(tokens = it.tokens + s.rest - given) }
        return out
    }

/** The [n] items that take the most of the context, largest first. */
fun Chat.heaviest(n: Int): List<Share> {
    if (meter.context <= 0) return emptyList()
    val s = scale
    if (s.total <= 0) return emptyList()
    return items.mapNotNull { it ->
        val sum = it.weights.sum()
        if (sum <= 0) return@mapNotNull null
        val label = if (it.kind == Kind.Tool) it.text.ifEmpty { commandLabel(it.detail) } else it.text.trim().substringBefore('\n')
        val note = when (it.kind) {
            Kind.User -> "Message"
            Kind.Assistant -> "Reply"
            Kind.Thinking -> "Reasoning"
            else -> "Command"
        }
        Share(label.ifEmpty { "Image" }, note, sum * s.rest / s.total)
    }.sortedByDescending { it.tokens }.take(n)
}
