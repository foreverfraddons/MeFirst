"""Runs the MeFirst tests in real Lua 5.1 (the Lua WoW uses) and builds README.md from the in-game guide."""
import sys, pathlib
from lupa.lua51 import LuaRuntime

root = pathlib.Path(__file__).resolve().parent.parent
addon = root / "MeFirst"
L = LuaRuntime(unpack_returned_tuples=True)
L.globals().ADDON_DIR = str(addon)
L.execute((root / "tests/wowmock.lua").read_text())
failed = L.execute((root / "tests/test_mefirst.lua").read_text())

# README from the same pages the guide shows
ns = L.globals().MF
lines = ["# MeFirst", "", "Auction queue watcher for World of Warcraft: Forever. Version " + ns.VERSION + ".", "",
         "This file is generated from the in-game guide (`/mf help`), so both always say the same thing.", ""]
docs = ns.DOCS
for i in range(1, len(docs) + 1):
    page = docs[i]
    lines += [f"## {i}. {page.title}", ""]
    body = page.body
    for j in range(1, len(body) + 1):
        t = body[j]
        if page.title == "Commands":
            cmd, sep, rest = t.partition("  ")
            lines.append(f"- `{cmd}` {rest}" if sep else f"- {t}")
        else:
            lines += [t, ""]
    lines.append("")
lines += ["## Install", "", "Unzip so you have `World of Warcraft\\_forever_\\Interface\\AddOns\\MeFirst\\MeFirst.toc`, then restart the game or `/reload`.", "",
          "Made by Fatedfr."]
(addon / "README.md").write_text("\n".join(lines).replace("\n\n\n", "\n\n") + "\n")
sys.exit(1 if failed else 0)
