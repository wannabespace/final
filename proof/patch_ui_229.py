# PROOF ONLY: applies the change proposed in anomalyco/blood#229 (a comment there, 22 Dec 2026) to
# a clone of Blood at v0.0.22: ui's Linux host names its optional libraries with
# '#pragma comment(lib, ...)' under Clang instead of inline assembly, which Blood refuses in an
# external package (-fno-gnu-inline-asm). Usage: patch_ui_229.py <blood clone>
import sys
p = sys.argv[1] + "/pkg/ui/linux/ui_linux.h"
s = open(p).read()
old = """#if defined(__ELF__) && (defined(__clang__) || defined(__GNUC__))
#  define UI_LINUX_DEP_LIB(lib) \\
     __asm__(".section .deplibs,\\"MS\\",%0x6fff4c04,1\\n.asciz \\"" lib "\\"\\n.previous")
#else"""
new = """#define UI_LINUX_PRAGMA(text) _Pragma(#text)
#if defined(__ELF__) && defined(__clang__)
#  define UI_LINUX_DEP_LIB(name) \\
     UI_LINUX_PRAGMA(comment(lib, name)) extern int ui_linux_deplib_unused(void)
#elif defined(__ELF__) && defined(__GNUC__)
#  define UI_LINUX_DEP_LIB(name) \\
     __asm__(".section .deplibs,\\"MS\\",%0x6fff4c04,1\\n.asciz \\"" name "\\"\\n.previous")
#else"""
if old not in s:
    sys.exit("patch_ui_229: the block to replace is not in " + p)
open(p, "w").write(s.replace(old, new))
print("patched", p)
