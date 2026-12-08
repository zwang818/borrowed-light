import bpy, sys
from pathlib import Path
from mathutils import Vector
path=Path(sys.argv[-1])
bpy.ops.wm.open_mainfile(filepath=str(path.parent/'striped-vascular-cube-and-socket.blend'))
s=bpy.context.scene
root=bpy.data.objects['Cube insertion / pose']
for o in s.objects:
 for m in o.modifiers:
  if m.name=='Inspection section':m.show_render=False
cam=s.camera;cam.location=(-4.2,-7,6.7)
cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.ortho_scale=3.8
s.render.resolution_x=s.render.resolution_y=384
s.render.film_transparent=True
s.render.image_settings.color_mode='RGBA'
s.cycles.samples=12
hidden={o.name:o.hide_render for o in s.objects}
materials=[]
for m in bpy.data.materials:
 if m.use_nodes:
  node=next((n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
  if node and node.inputs['Emission Strength'].default_value>0:
   materials.append((node,node.inputs['Emission Strength'].default_value))
# Match the old spine reader's red armor, dark steel and bronze edging.
colors={
 'Heat-aged copper':(.21,.052,.061),
 'Machined edge bronze':(.30,.17,.09),
 'Dark gunmetal':(.078,.085,.098),
 'Copper ribs / receiver':(.37,.16,.077),
}
for name,color in colors.items():
 m=bpy.data.materials.get(name)
 if m is None:continue
 tree=m.node_tree
 shader=next(n for n in tree.nodes if n.type=='BSDF_PRINCIPLED')
 shader.inputs['Base Color'].default_value=(*color,1)
 shader.inputs['Roughness'].default_value=.43
 noise=tree.nodes.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=92
 bump=tree.nodes.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.22;bump.inputs['Distance'].default_value=.025
 tree.links.new(noise.outputs['Fac'],bump.inputs['Height']);tree.links.new(bump.outputs['Normal'],shader.inputs['Normal'])
# Open the delivery mouth all the way up so the square enters without crossing the metal lip.
for name in ['Copper seat','Machined seat lip']:
 o=bpy.data.objects[name]
 bpy.ops.mesh.primitive_cube_add(size=1,location=(-1.1275,0,1.18))
 tool=bpy.context.object;tool.dimensions=(1.245,1.035,1.70)
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 bpy.context.view_layer.objects.active=o
 mod=o.modifiers.new('Clear insertion volume','BOOLEAN');mod.operation='DIFFERENCE';mod.object=tool
 bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(tool,do_unlink=True)
def render(name,cube,socket,z,power):
 root.location.z=z
 for o in s.objects:
  if o.type in ('MESH','CURVE'):
   o.hide_render=hidden[o.name] or (not cube if o.parent==root else not socket) or o.name.startswith('Deck')
 for n,value in materials:n.inputs['Emission Strength'].default_value=value*power
 s.render.filepath=str(path/name);bpy.ops.render.render(write_still=True)
render('socket.png',False,True,0,0)
render('docked-off.png',True,True,.04,0)
render('docked-on.png',True,True,.04,1)
for i in range(12):
 t=i/11
 entry=min(t/.42,1)
 sink=max(0,(t-.42)/.58)
 sink=sink*sink*(3-2*sink)
 root.location.x=-.61*(1-entry)
 render(f'seating-{i:02d}.png',True,True,.39-.35*sink,.05)
