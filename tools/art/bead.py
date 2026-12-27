import bpy,math
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
m=bpy.data.materials.new('m');m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(.93,.94,1,1);p.inputs['Metallic'].default_value=1;p.inputs['Roughness'].default_value=.025;p.inputs['Thin Film Thickness'].default_value=360;p.inputs['Thin Film IOR'].default_value=1.6
bpy.ops.mesh.primitive_uv_sphere_add(segments=128,ring_count=64,radius=1);o=bpy.context.object;o.data.materials.append(m);[setattr(q,'use_smooth',True) for q in o.data.polygons]
nt=m.node_tree;tc=nt.nodes.new('ShaderNodeTexCoord');n=nt.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=.9;n.inputs['Detail'].default_value=0;b=nt.nodes.new('ShaderNodeBump');b.inputs['Distance'].default_value=.22;nt.links.new(tc.outputs['Object'],n.inputs[0]);nt.links.new(n.outputs[0],b.inputs['Height']);nt.links.new(b.outputs[0],p.inputs['Normal'])
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;t=w.node_tree;g=t.nodes.new('ShaderNodeTexCoord');x=t.nodes.new('ShaderNodeSeparateXYZ');r=t.nodes.new('ShaderNodeValToRGB');mr=t.nodes.new('ShaderNodeMapRange');mr.inputs[1].default_value=-1;t.links.new(g.outputs['Generated'],x.inputs[0]);t.links.new(x.outputs['Y'],mr.inputs[0]);t.links.new(mr.outputs[0],r.inputs[0]);t.links.new(r.outputs[0],t.nodes['Background'].inputs[0])
st=[(0,(.02,.01,.08)),(.28,(.45,.10,.75)),(.44,(.02,.01,.06)),(.50,(.01,.01,.04)),(.53,(.9,.95,1.)),(.68,(.18,.45,1.)),(.86,(.03,.05,.25)),(1,(1.,1.,1.))];e=r.color_ramp.elements
while len(e)<len(st):e.new(.5)
for q,(a,c) in zip(e,st):q.position=a;q.color=(*c,1)
t.nodes['Background'].inputs[1].default_value=1.25
c=bpy.data.cameras.new('c');c.type='ORTHO';c.ortho_scale=2.06;co=bpy.data.objects.new('c',c);sc.collection.objects.link(co);co.location=(0,0,5);sc.camera=co
sc.render.engine='CYCLES';sc.cycles.samples=64;sc.render.film_transparent=True;sc.render.resolution_x=sc.render.resolution_y=320;sc.view_settings.view_transform='Standard';sc.render.filepath='bead.png';bpy.ops.render.render(write_still=True)
