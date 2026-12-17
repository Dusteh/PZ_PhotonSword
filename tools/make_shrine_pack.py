"""Render Photon Sword's 1x2 Monastic Shrine in Blender 5.x and pack into PZ B42 .pack + .tiles + depth map.

Run with:
    blender -b -P photon_sword/tools/make_shrine_pack.py && python3 photon_sword/tools/make_shrine_pack.py

Outputs:
    42/media/texturepacks/PhotonSwordShrine.pack
    42/media/PhotonSwordShrineDef.tiles
    common/media/depthmaps/DEPTH_ps_shrine_01.png
    common/media/tileGeometry.txt
    tools/shrine_preview.png  (8-tile sheet for visual inspection)
"""
import io
import math
import os
import struct

try:
    import bpy
    from mathutils import Vector
    IN_BLENDER = True
except ImportError:
    IN_BLENDER = False

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
RENDER_DIR = os.path.join(TOOLS_DIR, "rendered_shrine")
MOD_ROOT = os.path.normpath(os.path.join(TOOLS_DIR, "..", "PhotonSword", "Contents", "mods", "PhotonSwordSF"))
MEDIA_42 = os.path.join(MOD_ROOT, "42", "media")
MEDIA_COMMON = os.path.join(MOD_ROOT, "common", "media")

TILESET = "ps_shrine_01"
PACK_NAME = "PhotonSwordShrine"
TILEDEF_NAME = "PhotonSwordShrineDef"
TILESET_NUMBER = 1
COLUMNS = 8
W, H = 128, 256

TILE_LAYOUT = [
    ("S", "0,0", 0, (0.0, 0.0)),
    ("S", "1,0", 0, (1.0, 0.0)),
    ("E", "0,1", 90, (0.0, 1.0)),
    ("E", "0,0", 90, (0.0, 0.0)),
    ("W", "0,1", 270, (0.0, 1.0)),
    ("W", "0,0", 270, (0.0, 0.0)),
    ("N", "0,0", 180, (0.0, 0.0)),
    ("N", "1,0", 180, (1.0, 0.0)),
]


def i32(v):
    return struct.pack("<i", v)


def pstr(s):
    b = s.encode("ascii")
    return i32(len(b)) + b


def make_mat(name, color, roughness=0.5, metallic=0.0, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission and emission_strength > 0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def add_box(parent, name, loc, size, mat):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.data.materials.append(mat)
    o.parent = parent
    return o


def add_cyl(parent, name, loc, radius, depth, mat, verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    o.parent = parent
    return o


def add_cone(parent, name, loc, r1, r2, depth, mat, verts=6):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    o.parent = parent
    return o


def build_monastic_shrine():
    """Build 1x2 Monastic Shrine: warm cedar timber + pale carved stone + glowing cyan crystal prism + bronze braziers."""
    root = bpy.data.objects.new("ShrineRoot", None)
    bpy.context.collection.objects.link(root)

    wood_warm = make_mat("CedarWood", (0.34, 0.21, 0.11), roughness=0.62)
    wood_dark = make_mat("DarkTimber", (0.18, 0.11, 0.06), roughness=0.70)
    stone_pale = make_mat("PaleStone", (0.64, 0.62, 0.58), roughness=0.72)
    bronze = make_mat("BrushedBronze", (0.62, 0.48, 0.26), roughness=0.35, metallic=0.82)
    crystal = make_mat("PhotonCrystal", (0.18, 0.80, 1.0), roughness=0.12,
                       emission=(0.22, 0.85, 1.0), emission_strength=2.2)
    ember = make_mat("IncenseEmber", (1.0, 0.52, 0.16), roughness=0.2,
                     emission=(1.0, 0.48, 0.14), emission_strength=4.0)

    # Stepped timber plinth
    add_box(root, "PlinthLow", (0, 0, 0.06), (1.82, 0.78, 0.12), wood_dark)
    add_box(root, "PlinthMid", (0, 0, 0.15), (1.68, 0.68, 0.06), wood_warm)

    # Clean monastic wooden altar cabinet with vertical slat pilasters
    add_box(root, "Body", (0, 0, 0.48), (1.56, 0.56, 0.60), wood_warm)
    for sx in (-0.72, -0.28, 0.28, 0.72):
        for sy in (-0.275, 0.275):
            add_box(root, f"Slat_{sx}_{sy}", (sx, sy, 0.48), (0.08, 0.04, 0.60), wood_dark)

    # Front & back inlaid bronze meditation bar + glowing crystal strip
    add_box(root, "BarFront", (0, 0.29, 0.52), (0.48, 0.025, 0.04), bronze)
    add_box(root, "BarBack", (0, -0.29, 0.52), (0.48, 0.025, 0.04), bronze)
    add_box(root, "GlowFront", (0, 0.295, 0.44), (0.40, 0.02, 0.03), crystal)
    add_box(root, "GlowBack", (0, -0.295, 0.44), (0.40, 0.02, 0.03), crystal)

    # Pale stone altar tabletop slab
    add_box(root, "TopSlab", (0, 0, 0.82), (1.78, 0.74, 0.08), stone_pale)
    add_box(root, "TopRim", (0, 0, 0.775), (1.72, 0.70, 0.03), wood_dark)

    # Centerpiece: stepped stone pedestal + hovering faceted cyan photon crystal
    add_cyl(root, "PedestalLow", (0, 0, 0.885), 0.18, 0.05, stone_pale, 8)
    add_cyl(root, "PedestalRing", (0, 0, 0.925), 0.13, 0.03, bronze, 16)
    # Floating crystal (two hexagonal cones joined base-to-base)
    add_cone(root, "CrystalTop", (0, 0, 1.18), 0.085, 0.005, 0.19, crystal, 6)
    add_cone(root, "CrystalBot", (0, 0, 1.02), 0.005, 0.085, 0.13, crystal, 6)
    # Slender bronze framing arch behind crystal
    add_cyl(root, "ArchL", (-0.18, -0.02, 1.07), 0.016, 0.38, bronze, 10)
    add_cyl(root, "ArchR", (0.18, -0.02, 1.07), 0.016, 0.38, bronze, 10)
    add_box(root, "ArchTop", (0, -0.02, 1.26), (0.40, 0.032, 0.032), bronze)

    # Two bronze incense braziers on left & right ends with warm ember glow
    for side, bx in (("L", -0.64), ("R", 0.64)):
        add_cyl(root, f"BrazFoot_{side}", (bx, 0, 0.88), 0.085, 0.04, bronze, 12)
        add_cyl(root, f"BrazBowl_{side}", (bx, 0, 0.94), 0.11, 0.08, bronze, 12)
        add_cyl(root, f"Ember_{side}", (bx, 0, 0.985), 0.07, 0.02, ember, 10)

    return root


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
        try:
            scene.render.engine = eng
            break
        except Exception:
            pass
    scene.render.resolution_x = W
    scene.render.resolution_y = H
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("ShrineWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.20, 0.22, 0.24, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    def add_sun(name, rot_deg, energy, color):
        ld = bpy.data.lights.new(name, type="SUN")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)

    add_sun("KeyLight", (45, 15, -35), 2.8, (1.0, 0.97, 0.92))
    add_sun("FillLight", (65, -20, 140), 0.95, (0.65, 0.82, 0.95))

    cam_data = bpy.data.cameras.new("IsoCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = math.sqrt(2.0)
    cam_data.sensor_fit = "HORIZONTAL"
    cam_data.clip_start = 0.1
    cam_data.clip_end = 100.0
    cam_obj = bpy.data.objects.new("IsoCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return scene, cam_obj


def aim_camera_at_tile(cam_obj, tx, ty):
    cx = tx + 0.5
    cy = -(ty + 0.5)
    elev = math.radians(30.0)
    z_offset = (96.0 / 128.0) * math.sqrt(2.0) / math.cos(elev)
    target = Vector((cx, cy, z_offset))
    d = 12.0
    cam_pos = target + Vector((d * math.cos(elev) / math.sqrt(2.0),
                               -d * math.cos(elev) / math.sqrt(2.0),
                               d * math.sin(elev)))
    cam_obj.location = cam_pos
    direction = target - cam_pos
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def build_depth_image_from_alpha(im):
    from PIL import Image
    w, h = im.size
    px = im.load()
    depth = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dpx = depth.load()
    for y in range(h):
        t = max(0.0, min(1.0, (236.0 - y) / 192.0))
        dval = max(0.05, min(0.98, 0.74 - 0.30 * t))
        g = int(round(dval * 255))
        for x in range(w):
            if px[x, y][3] > 12:
                dpx[x, y] = (g, g, g, 255)
    return depth


def write_pack(named, path, pack_name=None):
    pack_name = pack_name or PACK_NAME
    from PIL import Image
    PAGE = 2048
    sprites = []
    for name, im in named:
        box = im.getbbox() or (0, 0, 1, 1)
        sprites.append((name, im.crop(box), box, im.size))
    pages, x, y, shelf = [[]], 0, 0, 0
    for sprite in sorted(sprites, key=lambda s: -s[1].height):
        w, h = sprite[1].size
        if x + w > PAGE:
            x, y, shelf = 0, y + shelf, 0
        if y + h > PAGE:
            pages.append([])
            x, y, shelf = 0, 0, 0
        pages[-1].append((sprite, x, y))
        x, shelf = x + w, max(shelf, h)
    data = b"PZPK" + i32(1) + i32(len(pages))
    for n, placed in enumerate(pages):
        page = Image.new("RGBA", (PAGE, PAGE), (0, 0, 0, 0))
        entries = b""
        for (name, im, box, size), px, py in placed:
            page.paste(im, (px, py))
            entries += pstr(name) + b"".join(i32(v) for v in (px, py, im.width, im.height, box[0], box[1], size[0], size[1]))
        used = page.getbbox() or (0, 0, 1, 1)
        page = page.crop((0, 0, PAGE, used[3]))
        png = io.BytesIO()
        page.save(png, "PNG", optimize=True)
        data += pstr(pack_name + str(n)) + i32(len(placed)) + i32(1) + entries + i32(len(png.getvalue())) + png.getvalue()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def write_tiles(props_list, path, tileset=None, number=None):
    tileset = tileset or TILESET
    number = number or TILESET_NUMBER
    data = b"tdef" + i32(1) + i32(1)
    count = len(props_list)
    rows = (count + COLUMNS - 1) // COLUMNS
    slots = COLUMNS * rows
    data += (tileset + "\n" + tileset + ".png\n").encode("ascii")
    data += i32(COLUMNS) + i32(rows) + i32(number) + i32(slots)
    for p in props_list:
        data += i32(len(p)) + b"".join((k + "\n" + v + "\n").encode("ascii") for k, v in p)
    data += i32(0) * (slots - count)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def write_sheet(images, path):
    from PIL import Image
    rows = (len(images) + COLUMNS - 1) // COLUMNS
    sheet = Image.new("RGBA", (W * COLUMNS, H * rows), (0, 0, 0, 0))
    for k, im in enumerate(images):
        sheet.paste(im, ((k % COLUMNS) * W, (k // COLUMNS) * H))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sheet.save(path)


def make_depth_material(tx, ty):
    """Exact B42 FBO depth shader: d = 0.99608 - 0.25098*((X - tx) + (-Y - ty)) - 0.50196*(Z / sqrt(6))."""
    m = bpy.data.materials.new(f"DepthMat_{tx}_{ty}")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()

    geom = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geom.outputs["Position"], sep.inputs["Vector"])

    sub_x = nt.nodes.new("ShaderNodeMath"); sub_x.operation = "SUBTRACT"
    sub_x.inputs[1].default_value = float(tx)
    nt.links.new(sep.outputs["X"], sub_x.inputs[0])

    add_y = nt.nodes.new("ShaderNodeMath"); add_y.operation = "ADD"
    add_y.inputs[1].default_value = float(ty)
    nt.links.new(sep.outputs["Y"], add_y.inputs[0])
    neg_y = nt.nodes.new("ShaderNodeMath"); neg_y.operation = "MULTIPLY"
    neg_y.inputs[1].default_value = -1.0
    nt.links.new(add_y.outputs[0], neg_y.inputs[0])

    sum_xy = nt.nodes.new("ShaderNodeMath"); sum_xy.operation = "ADD"
    nt.links.new(sub_x.outputs[0], sum_xy.inputs[0])
    nt.links.new(neg_y.outputs[0], sum_xy.inputs[1])

    mul_xy = nt.nodes.new("ShaderNodeMath"); mul_xy.operation = "MULTIPLY"
    mul_xy.inputs[1].default_value = 0.25098
    nt.links.new(sum_xy.outputs[0], mul_xy.inputs[0])

    mul_z = nt.nodes.new("ShaderNodeMath"); mul_z.operation = "MULTIPLY"
    mul_z.inputs[1].default_value = 0.50196 / math.sqrt(6.0)
    nt.links.new(sep.outputs["Z"], mul_z.inputs[0])

    term = nt.nodes.new("ShaderNodeMath"); term.operation = "ADD"
    nt.links.new(mul_xy.outputs[0], term.inputs[0])
    nt.links.new(mul_z.outputs[0], term.inputs[1])

    sub_d = nt.nodes.new("ShaderNodeMath"); sub_d.operation = "SUBTRACT"
    sub_d.use_clamp = True
    sub_d.inputs[0].default_value = 0.99608
    nt.links.new(term.outputs[0], sub_d.inputs[1])

    comb = nt.nodes.new("ShaderNodeCombineColor")
    nt.links.new(sub_d.outputs[0], comb.inputs["Red"])
    nt.links.new(sub_d.outputs[0], comb.inputs["Green"])
    nt.links.new(sub_d.outputs[0], comb.inputs["Blue"])

    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(comb.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.0

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def bisect_copy(src_obj, plane_co, plane_no):
    import bmesh
    copy_data = src_obj.data.copy()
    copy_obj = bpy.data.objects.new(src_obj.name + "_slice", copy_data)
    bpy.context.collection.objects.link(copy_obj)
    bm = bmesh.new()
    bm.from_mesh(copy_data)
    bmesh.ops.transform(bm, matrix=src_obj.matrix_world, verts=bm.verts)
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    bmesh.ops.bisect_plane(
        bm, geom=geom,
        plane_co=Vector(plane_co),
        plane_no=Vector(plane_no),
        clear_outer=True,
        clear_inner=False,
    )
    bm.to_mesh(copy_data)
    bm.free()
    return copy_obj


def render_tiles():
    os.makedirs(RENDER_DIR, exist_ok=True)
    scene, cam_obj = setup_scene()
    shrine = build_monastic_shrine()

    bpy.ops.object.select_all(action="DESELECT")
    mesh_objs = [o for o in shrine.children if o.type == "MESH"]
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = "ShrineMesh"
    joined.hide_render = True

    for idx, (facing, grid_pos, rot_deg, (tx, ty)) in enumerate(TILE_LAYOUT):
        if facing in ("S", "N"):
            shrine.location = (1.0, -0.5, 0.0)
            shrine.rotation_euler = (0, 0, math.radians(rot_deg))
            plane_co = (1.0, 0.0, 0.0)
            plane_no = (1.0, 0.0, 0.0) if tx == 0.0 else (-1.0, 0.0, 0.0)
        else:
            shrine.location = (0.5, -1.0, 0.0)
            shrine.rotation_euler = (0, 0, math.radians(rot_deg))
            plane_co = (0.0, -1.0, 0.0)
            plane_no = (0.0, -1.0, 0.0) if ty == 0.0 else (0.0, 1.0, 0.0)

        bpy.context.view_layer.update()
        sliced = bisect_copy(joined, plane_co, plane_no)

        aim_camera_at_tile(cam_obj, tx, ty)
        scene.view_settings.view_transform = "Standard"
        scene.render.filepath = os.path.join(RENDER_DIR, f"tile_{idx}.png")
        bpy.ops.render.render(write_still=True)

        dmat = make_depth_material(tx, ty)
        sliced.data.materials.clear()
        sliced.data.materials.append(dmat)
        scene.view_settings.view_transform = "Raw"
        scene.render.filepath = os.path.join(RENDER_DIR, f"depth_{idx}.png")
        bpy.ops.render.render(write_still=True)

        bpy.data.objects.remove(sliced, do_unlink=True)
        bpy.data.materials.remove(dmat, do_unlink=True)

    print(f"Rendered 8 color + 8 exact 3D depth tiles to {RENDER_DIR}")


def pack_tiles():
    from PIL import Image
    rendered = []
    depths = []
    props_list = []
    for idx, (facing, grid_pos, _, _) in enumerate(TILE_LAYOUT):
        im = Image.open(os.path.join(RENDER_DIR, f"tile_{idx}.png")).convert("RGBA")
        dim = Image.open(os.path.join(RENDER_DIR, f"depth_{idx}.png")).convert("RGBA")
        rendered.append((f"{TILESET}_{idx}", im))
        depths.append(dim)
        props_list.append([
            ("BlocksPlacement", ""),
            ("CustomName", "Shrine"),
            ("Facing", facing),
            ("GroupName", "Monastic"),
            ("IsLow", ""),
            ("IsMoveAble", ""),
            ("IsTable", ""),
            ("Material", "Wood"),
            ("PickUpWeight", "140"),
            ("SpriteGridPos", grid_pos),
            ("Surface", "32"),
            ("solidtrans", ""),
        ])

    write_pack(rendered, os.path.join(MEDIA_42, "texturepacks", PACK_NAME + ".pack"))
    write_tiles(props_list, os.path.join(MEDIA_42, TILEDEF_NAME + ".tiles"))
    write_sheet(depths, os.path.join(MEDIA_COMMON, "depthmaps", "DEPTH_" + TILESET + ".png"))
    os.makedirs(MEDIA_COMMON, exist_ok=True)
    geom_file = os.path.join(MEDIA_COMMON, "tileGeometry.txt")
    if not os.path.exists(geom_file):
        open(geom_file, "w").close()
    write_sheet([im for _, im in rendered], os.path.join(TOOLS_DIR, "shrine_preview.png"))
    print(f"Built {PACK_NAME}.pack, {TILEDEF_NAME}.tiles, DEPTH_{TILESET}.png, and shrine_preview.png")


if __name__ == "__main__":
    if IN_BLENDER:
        render_tiles()
    else:
        pack_tiles()
