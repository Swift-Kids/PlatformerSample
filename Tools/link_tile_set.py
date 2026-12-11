#!/usr/bin/env python3
"""Make the tile maps in a scene .sks refer to their tile set BY NAME, the way
Xcode saves them, instead of carrying a private copy of the tile set.

    python3 Tools/link_tile_set.py PlatformerSample/GameScene.sks

Why: when SpriteKit itself archives a scene (as Tools/build_level.swift does),
each SKTileMapNode embeds a full copy of its SKTileSet. Xcode instead stores
`_tileSet = nil` plus `_tileSetName = "Tiles"`, and SpriteKit loads Tiles.sks
from the app bundle by that name. With an embedded copy, changes you make in
Tiles.sks would never reach the level.

This edits the archive as a property list (no SpriteKit involved):
  * every tile map: _tileSet -> nil, _tileSetName -> the tile set's name
  * objects nothing refers to any more (the old copy) are removed
Painted cells are untouched: `_rawTiles` stores each cell as an index into the
tile set's group list, which is the same list in Tiles.sks.
"""
import plistlib
import sys

path = sys.argv[1]
archive = plistlib.load(open(path, "rb"))
objs = archive["$objects"]


def obj(uid):
    return objs[uid.data]


def class_name(o):
    return obj(o["$class"])["$classname"] if isinstance(o, dict) and "$class" in o else None


# 1. Point every tile map at its tile set by name.
linked = 0
for o in objs:
    if class_name(o) != "SKTileMapNode" or o.get("_tileSet", plistlib.UID(0)).data == 0:
        continue
    tile_set = obj(o["_tileSet"])
    name = obj(tile_set["_name"])
    if not isinstance(name, str) or not name:
        sys.exit(f"{path}: a tile map's tile set has no name; give the SKTileSet a name first")
    objs.append(name)
    o["_tileSetName"] = plistlib.UID(len(objs) - 1)
    o["_tileSet"] = plistlib.UID(0)  # $null
    linked += 1
    print(f"{path}: tile map {obj(o['_name'])!r} now uses tile set {name!r} by name")

if linked == 0:
    sys.exit(f"{path}: no tile map with an embedded tile set found (already linked?)")


# 2. Drop objects nothing refers to any more (the old embedded tile set).
def uids_in(value):
    if isinstance(value, plistlib.UID):
        yield value.data
    elif isinstance(value, dict):
        for v in value.values():
            yield from uids_in(v)
    elif isinstance(value, list):
        for v in value:
            yield from uids_in(v)


reachable = {0}  # index 0 is always "$null"
todo = list(uids_in(archive["$top"]))
while todo:
    index = todo.pop()
    if index not in reachable:
        reachable.add(index)
        todo.extend(uids_in(objs[index]))

new_index = {old: new for new, old in enumerate(sorted(reachable))}


def remap(value):
    if isinstance(value, plistlib.UID):
        return plistlib.UID(new_index[value.data])
    if isinstance(value, dict):
        return {k: remap(v) for k, v in value.items()}
    if isinstance(value, list):
        return [remap(v) for v in value]
    return value


removed = len(objs) - len(reachable)
archive["$objects"] = [remap(objs[i]) for i in sorted(reachable)]
archive["$top"] = remap(archive["$top"])
plistlib.dump(archive, open(path, "wb"), fmt=plistlib.FMT_BINARY)
print(f"{path}: removed {removed} objects that belonged to the embedded copy")
