"""Runs Battleground Manager's tests on Lua 5.1, the WoW Lua version, through lupa (pip install lupa)."""
import os
import sys

import lupa.lua51 as lupa

here = os.path.dirname(os.path.abspath(__file__))
os.chdir(here)
lua = lupa.LuaRuntime(unpack_returned_tuples=True)

# Every Lua file of the addon must compile on 5.1.
addon = os.path.join(here, "..")
compiles = lua.eval("function(source, name) local fn, err = loadstring(source, name); return fn ~= nil, err end")
for name in sorted(os.listdir(addon)):
    if name.endswith(".lua"):
        ok, err = compiles(open(os.path.join(addon, name), encoding="utf-8").read(), name)
        print(("SYNTAX OK  " if ok else "SYNTAX ERR ") + name + ("" if ok else "  " + str(err)))
        if not ok:
            sys.exit(1)

results = lua.execute('return dofile("test.lua")')
for index in range(1, len(results["lines"]) + 1):
    print(results["lines"][index])
print(f"\n{results['pass']} passed, {results['fail']} failed")
sys.exit(1 if results["fail"] else 0)
