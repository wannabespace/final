package com.wannabespace.finalapp.kit

/** The scripts the phone runs on a machine. The Mac runs most of them on its own folders; the phone
 *  runs them over a second ssh channel, so the server needs no new requests. */
object Script {
    /** What final --attach prints once it is joined to the server. */
    const val ATTACHED = "final-attached"
    const val NEED = "final-need "
    internal const val MARK = "final-out"

    /** Joins the server, or says Final is not there (the phone cannot put it there: the Mac app does,
     *  the first time it opens a folder on that machine). A Mac's Final is the app, linked at
     *  ~/.local/bin/final. */
    val attach = $$"""
        export PATH="$HOME/.local/bin:$PATH:/opt/homebrew/bin:/usr/local/bin"
        f="$HOME/.final/bin/final"
        [ -x "$f" ] || f="$HOME/.local/bin/final"
        [ -x "$f" ] || { echo "final-need $(uname -sm)"; exit 0; }
        exec "$f" --attach
    """.trimIndent() + "\n"

    /** [script] run by sh with [args], its words after a mark the reader finds past any login noise. */
    fun command(script: String, args: List<String> = emptyList()): String {
        val body = $$"""PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:/home/linuxbrew/.linuxbrew/bin:$HOME/.local/bin"; printf '$${MARK}\n'; """ + script
        return "sh -c " + quoted(body) + " sh " + args.joinToString(" ") { quoted(it) }
    }

    /** What a [command] printed after its mark. */
    fun output(raw: String): String? = if ("$MARK\n" in raw) raw.substringAfter("$MARK\n") else null

    /** The folders in $1 (the home folder when empty): where it is, then one a line. */
    val folders = $$"""if [ -n "$1" ]; then cd "$1" || exit 1; else cd || exit 1; fi; shift; for k do [ "$k" -ef . ] && cd "$k" && break; done; printf '%s\n' "$PWD"; ls -1pL 2>/dev/null | grep '/$'; exit 0"""

    /** The folders the server has chats in, the latest active first, as each log's first line: what
     *  final projects prints (projects_main in cli/commands.blood). */
    val projects = $$"""f="$HOME/.local/bin/final"; [ -x "$f" ] || exit 0; "$f" projects 2>&1 || :"""

    /** The files of $1 for the @ list (worktrees/folder_scripts.blood's LIST_SCRIPT). */
    val files = $$"""cd "$1" || exit 0; if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then git ls-files -co --exclude-standard; else find . -type f -not -path '*/.*' -not -path '*/node_modules/*' 2>/dev/null; fi | head -20000"""

    /** The folder's branch, what is uncommitted (files, lines added, lines removed: changesNote), its
     *  local branches and its worktrees (SCAN_SCRIPT). */
    val scan = $$"""
        exec </dev/null 2>/dev/null
        cd "$1" || exit 0
        note() { (cd "$1" && cd "$(git rev-parse --show-toplevel)" || exit 0; s=$(git -c core.quotePath=false status --porcelain --untracked-files=all); { git diff --numstat --no-ext-diff --no-textconv "$(git rev-parse --verify -q HEAD || echo 4b825dc642cb6eb9a060e54bf8d69288fbee4904)"; printf '%s\n' "$s" | sed -n 's/^?? //p' | head -n 200 | tr '\n' '\0' | xargs -0 grep -Ihc -m 10000 ''; } | awk -v n="$(printf '%s' "$s" | grep -c .)" '{a+=$1; d+=$2} END {printf "%d\t%d\t%d", n, a, d}'); }
        b=$(git symbolic-ref --short -q HEAD || git rev-parse --short HEAD)
        printf 'branch\t%s\n' "$b"
        [ -n "$b" ] && printf 'here\t%s\n' "$(note .)"
        [ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] && printf 'top\n'
        git rev-parse --verify -q HEAD >/dev/null && printf 'born\n'
        git for-each-ref --sort=-committerdate --format='head%09%(refname:short)' refs/heads
        git worktree list --porcelain | sed '1,/^$/d' | while IFS= read -r l; do
        case "$l" in
        'worktree '*) p=${l#worktree }; if [ ! -e "$p/.git" ] || [ "$p" -ef . ]; then while IFS= read -r l && [ -n "$l" ]; do :; done; fi ;;
        'HEAD '*) h=${l#HEAD } ;;
        detached) printf 'loose\t%s\t%.7s\t%s\n' "$p" "$h" "$(note "$p")" ;;
        'branch refs/heads/'*) b=${l#branch refs/heads/}; m=0; log=$(git reflog show --format=%H "refs/heads/$b"); [ "$(git rev-list --count "HEAD..refs/heads/$b")" = 0 ] && [ "$(printf '%s\n' "$log" | wc -l)" -gt 1 ] && [ "$(printf '%s\n' "$log" | head -1)" != "$(printf '%s\n' "$log" | tail -1)" ] && m=1; printf 'tree\t%s\t%s\t%s\t%s\n' "$p" "$b" "$m" "$(note "$p")" ;;
        esac
        done
    """.trimIndent()

    /** Makes a worktree in folder $2 of $1 on a new branch $3 from $4 (TREE_SCRIPT). */
    val tree = $$"""
        exec </dev/null 2>&1
        git -C "$1" worktree add -b "$3" "$2" ${4:+"$4"} && : > "$(git -C "$2" rev-parse --absolute-git-dir)/final" && printf 'final-made\t%s\n' "$2"
    """.trimIndent()

    /** What chat $1's commands left running: its process groups, a mark, then ps. */
    val jobs = $$"""cat "$HOME/.final/procs/$1" 2>/dev/null; echo final-ps; ps -axo pid=,pgid=,etime=,command= 2>/dev/null"""

    /** Stops process $1, as the Mac's stop button does. */
    val kill = $$"""kill "$1""""

    /** Says gone, a tab and the folder for each of the folders given that is not there: the worktrees
     *  of the rows in view, all in one call, so a row says Removed with no check of its own. */
    val goneAll = $$"""for d in "$@"; do [ -d "$d" ] || printf 'gone\t%s\n' "$d"; done; exit 0"""

    /** Says what is at path $1 (/~/ its home's), and with $2 then sends a file's bytes from the $2nd on
     *  (1 its first), or with $3 too only its first $3 (Copies.swift, the same text). */
    val file = $$"""
        exec </dev/null 2>/dev/null
        f=$1
        case "$f" in "/~/"*) f=$HOME/${f#"/~/"} ;; esac
        [ -d "$f" ] && { printf 'dir\t%s\n' "$(ls "$f" | wc -l | tr -d ' ')"; exit 0; }
        [ -f "$f" ] || { echo gone; exit 0; }
        [ -r "$f" ] || { echo shut; exit 0; }
        printf 'file\t%s\t%s\n' "$(wc -c < "$f" | tr -d ' ')" "$(stat -c %Y "$f" || stat -f %m "$f")"
        [ -n "$2" ] || exit 0
        if [ -n "$3" ]; then head -c "$3" "$f"; elif [ "$2" -gt 1 ]; then tail -c "+$2" "$f"; else cat "$f"; fi
    """.trimIndent() + "\n"

    /** The person's own commands: the machine's ~/.final/commands, which the Mac window reads there
     *  too (the server never does). */
    val commands = $$"""cat "$HOME/.final/commands" 2>/dev/null; exit 0"""

    /** What Final keeps under ~/.final there, in kilobytes: disk, its total and its free for the disk
     *  it is on, then each thing there with its size (a kind's parts on lines of their own), then
     *  all, the whole folder. Read only. */
    val storage = $$"""
        exec </dev/null 2>/dev/null
        cd "$HOME/.final" || exit 0
        df -kP . | awk 'NR==2 {print "disk\t" $2 "\t" $4}'
        for p in db:final.db db:final.db-wal db:final.db-shm backup:backup chats:chats bots:bots images:images pictures:pictures logs:server.log logs:server.log.1 agents:agy agents:codex agents:grok; do
          f=${p#*:}
          [ -e "$f" ] && printf '%s\t%s\n' "${p%%:*}" "$(du -sk "$f" | cut -f1)"
        done
        printf 'all\t%s\n' "$(du -sk . | cut -f1)"
    """.trimIndent() + "\n"
}
