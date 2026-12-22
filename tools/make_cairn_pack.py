"""Render Photon Sword's Meditation Cairn (one tile) in Blender 5.x and pack it for PZ B42: .pack + .tiles + depth map.
A small stack of river stones with a Photon crystal resting on top, glowing cyan, as the Monastic Shrine's crystal.

Run with:
    blender -b -P photon_sword/tools/make_cairn_pack.py && python3 -I photon_sword/tools/make_cairn_pack.py

Outputs:
    42/media/texturepacks/PhotonSwordCairn.pack
    42/media/PhotonSwordCairnDef.tiles      (tileset ps_cairn_01, one tile)
    common/media/depthmaps/DEPTH_ps_cairn_01.png
    tools/cairn_preview.png
    and the build menu's icon, Build_PS_MeditationCairn, in the same pack

It reuses make_shrine_pack.py's scene, camera, depth shader and writers. A cairn looks the same from every side, so
it has one facing (as the game's own stone cairn).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_shrine_pack as shrine

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
RENDER_DIR = os.path.join(TOOLS_DIR, "rendered_cairn")
TILESET = "ps_cairn_01"
PACK_NAME = "PhotonSwordCairn"
TILEDEF_NAME = "PhotonSwordCairnDef"
TILESET_NUMBER = 1
ICON = "Build_PS_MeditationCairn"  # the build menu's icon (the entity's xuiSkin Icon), packed with the tile


def add_stone(parent, name, loc, size, rot_deg, mat):
    """A smooth, flattened river stone: a UV sphere scaled to size (full widths), turned rot_deg about Z."""
    import bpy
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.5, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.rotation_euler = (0, 0, math.radians(rot_deg))
    bpy.ops.object.shade_smooth()
    o.data.materials.append(mat)
    o.parent = parent
    return o


def build_cairn():
    """The cairn on tile (0, 0): centred at its middle (0.5, -0.5) in Blender, about 0.75 high."""
    import bpy
    root = bpy.data.objects.new("CairnRoot", None)
    bpy.context.collection.objects.link(root)
    greys = [shrine.make_mat(f"Stone{i}", c, roughness=0.8) for i, c in enumerate(
        [(0.42, 0.41, 0.38), (0.52, 0.50, 0.46), (0.36, 0.35, 0.34), (0.58, 0.56, 0.52), (0.46, 0.44, 0.42)])]
    moss = shrine.make_mat("Moss", (0.22, 0.30, 0.14), roughness=0.9)
    crystal = shrine.make_mat("PhotonCrystal", (0.18, 0.80, 1.0), roughness=0.12,
                              emission=(0.22, 0.85, 1.0), emission_strength=2.6)
    cx, cy = 0.5, -0.5
    # Stones from the bottom up: (width, depth, height), turn, offset.
    stack = [
        ((0.62, 0.52, 0.20), 10, (0.0, 0.0)),
        ((0.50, 0.42, 0.17), -25, (0.02, -0.01)),
        ((0.40, 0.34, 0.15), 40, (-0.02, 0.01)),
        ((0.30, 0.26, 0.13), -5, (0.01, 0.0)),
        ((0.21, 0.18, 0.10), 60, (0.0, 0.01)),
    ]
    z = 0.0
    for i, (size, rot, (ox, oy)) in enumerate(stack):
        h = size[2]
        add_stone(root, f"Stone_{i}", (cx + ox, cy + oy, z + h * 0.42), size, rot, greys[i % len(greys)])
        z += h * 0.78
    add_stone(root, "MossPatch", (cx - 0.12, cy + 0.05, 0.07), (0.20, 0.14, 0.05), 20, moss)
    # Two pebbles at the foot.
    add_stone(root, "Pebble_0", (cx + 0.30, cy + 0.18, 0.035), (0.12, 0.10, 0.07), 35, greys[3])
    add_stone(root, "Pebble_1", (cx - 0.26, cy - 0.24, 0.03), (0.10, 0.09, 0.06), -15, greys[1])
    # The crystal: two hexagonal cones base to base, standing on the top stone.
    shrine.add_cone(root, "CrystalBot", (cx, cy, z + 0.05), 0.005, 0.055, 0.09, crystal, 6)
    shrine.add_cone(root, "CrystalTop", (cx, cy, z + 0.16), 0.055, 0.005, 0.14, crystal, 6)
    return root


def render_tiles():
    import bpy
    os.makedirs(RENDER_DIR, exist_ok=True)
    scene, cam_obj = shrine.setup_scene()
    root = build_cairn()
    bpy.ops.object.select_all(action="DESELECT")
    meshes = [o for o in root.children if o.type == "MESH"]
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = "CairnMesh"
    shrine.aim_camera_at_tile(cam_obj, 0.0, 0.0)
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = os.path.join(RENDER_DIR, "tile_0.png")
    bpy.ops.render.render(write_still=True)
    # The depth pass: the same mesh with the game's depth shader, every material swapped for it.
    dmat = shrine.make_depth_material(0.0, 0.0)
    joined.data.materials.clear()
    joined.data.materials.append(dmat)
    scene.view_settings.view_transform = "Raw"
    scene.render.filepath = os.path.join(RENDER_DIR, "depth_0.png")
    bpy.ops.render.render(write_still=True)
    print(f"Rendered the cairn's color and depth to {RENDER_DIR}")


def pack_tiles():
    from PIL import Image
    im = Image.open(os.path.join(RENDER_DIR, "tile_0.png")).convert("RGBA")
    depth = Image.open(os.path.join(RENDER_DIR, "depth_0.png")).convert("RGBA")
    props = [
        ("BlocksPlacement", ""),
        ("CustomName", "Meditation Cairn"),
        ("GroupName", "Photon"),
        ("IsLow", ""),
        ("Material", "Stone"),
        ("solidtrans", ""),
    ]
    crop = im.crop(im.getbbox())
    side = max(crop.size)
    icon = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    icon.alpha_composite(crop, ((side - crop.width) // 2, (side - crop.height) // 2))
    icon = icon.resize((64, 64), Image.LANCZOS)
    shrine.write_pack([(f"{TILESET}_0", im), (ICON, icon)],
                      os.path.join(shrine.MEDIA_42, "texturepacks", PACK_NAME + ".pack"), pack_name=PACK_NAME)
    shrine.write_tiles([props], os.path.join(shrine.MEDIA_42, TILEDEF_NAME + ".tiles"), tileset=TILESET,
                       number=TILESET_NUMBER)
    shrine.write_sheet([depth], os.path.join(shrine.MEDIA_COMMON, "depthmaps", "DEPTH_" + TILESET + ".png"))
    shrine.write_sheet([im], os.path.join(TOOLS_DIR, "cairn_preview.png"))
    print(f"Built {PACK_NAME}.pack, {TILEDEF_NAME}.tiles, DEPTH_{TILESET}.png and cairn_preview.png")


if __name__ == "__main__":
    if shrine.IN_BLENDER:
        render_tiles()
    else:
        pack_tiles()
