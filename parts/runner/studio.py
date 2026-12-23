"""Neutral clay turntable lighting, scale in metres."""
import bpy
from mathutils import Vector
from capture import ROOT


def surface(name, grey, roughness=.65):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    node = mat.node_tree.nodes.get('Principled BSDF')
    node.inputs['Base Color'].default_value = (grey, grey, grey, 1)
    node.inputs['Roughness'].default_value = roughness
    return mat


def geometry(name, vertices, faces, material, subdiv=1, thickness=0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(z, x, y) for x, y, z in vertices], [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(material)
    for face in mesh.polygons:
        face.use_smooth = True
    if subdiv:
        obj.modifiers.new("Limit surface", 'SUBSURF').render_levels = subdiv
    if thickness:
        mod = obj.modifiers.new("Edge", 'SOLIDIFY')
        mod.thickness = thickness
        mod.offset = 0
    return obj


def aim(obj, position, target):
    obj.location = position
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()


def softbox(position, size, watts, target=(0, 0, 1)):
    bpy.ops.object.light_add(type='AREA')
    light = bpy.context.object
    aim(light, position, target)
    light.data.energy = watts
    light.data.size = size


def studio(height, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.compute_device_type = 'METAL'
    prefs.refresh_devices()
    for d in prefs.devices:
        d.use = d.type == 'METAL'
    assert any(d.use for d in prefs.devices), "Metal unavailable"
    print('GPU:', [d.name for d in prefs.devices if d.use])
    scene.cycles.device = 'GPU'
    scene.cycles.samples = samples
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = int(height * .84)
    scene.render.resolution_y = height
    scene.render.image_settings.file_format = 'PNG'
    scene.world = bpy.data.worlds.new('Sweep')
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get('Background').inputs[0].default_value = (.18, .18, .18, 1)
    bpy.ops.mesh.primitive_plane_add(size=1000)
    bpy.context.object.data.materials.append(surface("Paper", .73))
    softbox((2, -1.4, 3.8), 1.65, 285)
    softbox((-1.5, 1.3, 2.5), 1.5, 310)
    softbox((.8, 2, 1.7), 2.2, 80)
    softbox((0, 7, 5), 10, 1550, (0,8,0))
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    scene.camera.data.type = 'ORTHO'
    scene.camera.data.ortho_scale = 2.04
    return scene


def expose(scene, label):
    for view, position in [('side', (0, -6, 1.03)), ('three-quarter', (-3.6, -4.8, 1.64))]:
        aim(scene.camera, position, (0, 0, .92))
        scene.render.filepath = str(ROOT / f'{label}-{view}.png')
        bpy.ops.render.render(write_still=True)
