import bpy,math,sys
from mathutils import Vector as V
mode=sys.argv[-3];W=int(sys.argv[-2]);TN=sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;C=sc.collection
LW,LH={'phone':(390,700),'app':(1280,860)}.get(mode,(728,640))
X=lambda p:(p-LW/2)/100;Y=lambda p:(LH/2-p)/100
def mat(n,**k):
    m=bpy.data.materials.new(n);m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF']
    for a,v in k.items():
        a=a.replace('_',' ')
        p.inputs[a].default_value=(*v,1) if isinstance(v,tuple) and len(v)==3 and a!='Subsurface Radius' else v
    return m
chrome=mat('chrome',Base_Color=(.86,.90,1),Metallic=1.,Roughness=.045)
irid=mat('irid',Base_Color=(.80,.86,1),Metallic=1.,Roughness=.06,Thin_Film_Thickness=430.,Thin_Film_IOR=1.7)
dark=mat('dark',Base_Color=(.012,.014,.05),Roughness=.25)
def grad(n,stops,axis=(1,-.55),emit=.0,**k):
    m=mat(n,**k);t=m.node_tree;g=t.nodes.new('ShaderNodeTexCoord');s=t.nodes.new('ShaderNodeVectorMath');s.operation='DOT_PRODUCT';l=math.hypot(*axis);s.inputs[1].default_value=(axis[0]/l,axis[1]/l,0);mp=t.nodes.new('ShaderNodeMapRange');mp.inputs[1].default_value=-5.2;mp.inputs[2].default_value=5.2;r=t.nodes.new('ShaderNodeValToRGB');e=r.color_ramp.elements
    while len(e)<len(stops):e.new(.5)
    for q,(p,c) in zip(e,stops):q.position=p;q.color=(*c,1)
    t.links.new(g.outputs['Object'],s.inputs[0]);t.links.new(s.outputs['Value'],mp.inputs[0]);t.links.new(mp.outputs[0],r.inputs[0]);p=t.nodes['Principled BSDF'];t.links.new(r.outputs[0],p.inputs['Base Color'])
    if emit:t.links.new(r.outputs[0],p.inputs['Emission Color']);p.inputs['Emission Strength'].default_value=emit
    return m
core=grad('core',[(0,(.0,.30,1)),(.38,(.10,.13,1)),(.68,(.42,.05,1)),(1,(1,.04,.55))],emit=.42,Roughness=.35,Coat_Weight=1.)
glass=mat('glass',Base_Color=(.90,.95,1),Transmission_Weight=1.,Roughness=.015,IOR=1.42,Specular_IOR_Level=.8)
neon=lambda n,c,s:mat(n,Base_Color=c,Emission_Color=c,Emission_Strength=s)
cy=neon('cy',(.05,.85,1),3.2);mg=neon('mg',(1,.08,.62),3.2)
candy=lambda n,c:mat(n,Base_Color=c,Roughness=.10,Coat_Weight=1.,Coat_Roughness=.02,Subsurface_Weight=.1,Subsurface_Radius=(.4,.4,.4),Subsurface_Scale=.1,Emission_Color=c,Emission_Strength=.05)
def rr(x0,y0,x1,y1,r,n=14):
    P=[]
    for cx,cy_,a in((x1-r,y0+r,-90),(x1-r,y1-r,0),(x0+r,y1-r,90),(x0+r,y0+r,180)):
        for i in range(n+1):
            t=math.radians(a+90*i/n);P.append((X(cx+r*math.cos(t)),Y(cy_+r*math.sin(t))))
    return P
circ=lambda x,y,r,n=72:[(X(x+r*math.cos(i/n*math.tau)),Y(y+r*math.sin(i/n*math.tau))) for i in range(n)]
def curve(n,polys,m,z=0,ext=.1,bev=.0,res=8,dim='2D',closed=True,off=0):
    c=bpy.data.curves.new(n,'CURVE');c.dimensions=dim;c.extrude=ext;c.bevel_depth=bev;c.bevel_resolution=res;c.offset=off
    if dim=='2D':c.fill_mode='BOTH'
    for P in polys:
        s=c.splines.new('POLY');s.points.add(len(P)-1);s.use_cyclic_u=closed
        for q,p in zip(s.points,P):q.co=(p[0],p[1],p[2] if len(p)>2 else 0,1)
    o=bpy.data.objects.new(n,c);C.objects.link(o);o.location.z=z;c.materials.append(m)
    for s in c.splines:s.use_smooth=True
    return o
tube=lambda n,P,r,m,z,closed=True:curve(n,[P],m,z,0,r,10,'3D',closed)
def lathe(n,prof,m,x,y,z=0,seg=128,teeth=0,depth=0):
    vs=[];fs=[]
    for r,h in prof:
        for k in range(seg):
            a=k/seg*math.tau;q=r-(depth*(.5+.5*math.cos(a*teeth)) if teeth and r>.6*max(p[0] for p in prof) else 0);vs.append((q*math.cos(a),q*math.sin(a),h))
    for j in range(len(prof)-1):
        for k in range(seg):a=j*seg+k;b=j*seg+(k+1)%seg;fs.append((a,b,b+seg,a+seg))
    me=bpy.data.meshes.new(n);me.from_pydata(vs,[],fs);me.materials.append(m);[setattr(p,'use_smooth',True) for p in me.polygons];o=bpy.data.objects.new(n,me);C.objects.link(o);o.location=(X(x),Y(y),z);return o

TH=dict(
 black=dict(R=58,wr=20,body=dict(Base_Color=(.12,.10,.30),Metallic=1.,Roughness=.11,Coat_Weight=1.,Coat_Roughness=.02,Thin_Film_IOR=1.8),film=(330,470),desk=(.008,.007,.028),dr=.14,led=(.05,.85,1),slot=(.004,.008,.03),ch=(.004,.006,.03),world=(.035,.03,.13),key=900,cap=(.42,.42,.62),bt=[(.02,.62,1),(.42,.10,1),(1,.05,.55)],pk=(1,.15,.75)),
 ice=dict(R=66,wr=30,body=dict(Base_Color=(.46,.52,.80),Metallic=.0,Roughness=.10,Coat_Weight=1.,Coat_Roughness=.01,Coat_IOR=1.7,Subsurface_Weight=.4,Subsurface_Radius=(.6,.7,1.),Subsurface_Scale=.3,Thin_Film_IOR=2.1,Specular_IOR_Level=1.),film=(380,620),desk=(.42,.47,.74),dr=.30,led=(.42,.25,1),slot=(.40,.45,.80),ch=(.30,.40,.85),world=(.34,.38,.60),key=300,cap=(.80,.82,.95),bt=[(.10,.45,1),(.45,.20,1),(1,.12,.60)],pk=(1,.55,.9)),
 holo=dict(R=74,wr=24,body=dict(Base_Color=(.90,.90,1),Metallic=1.,Roughness=.10,Coat_Weight=.6,Coat_Roughness=.02,Thin_Film_IOR=2.3),film=(180,880),desk=(.10,.015,.30),dr=.18,led=(1,.10,.70),slot=(.03,.004,.08),ch=(.03,.004,.10),world=(.25,.16,.50),key=700,cap=(.62,.55,.85),bt=[(.0,.75,1),(.55,.10,1),(1,.05,.50)],pk=(1,.2,.8)),
 cobalt=dict(R=66,wr=22,body=dict(Base_Color=(.004,.055,.62),Metallic=.35,Roughness=.07,Coat_Weight=1.,Coat_Roughness=.01,Coat_IOR=1.8),film=None,desk=(.004,.018,.16),dr=.14,led=(1,.22,.02),slot=(.002,.006,.05),ch=(.002,.010,.08),world=(.03,.08,.36),key=1000,cap=(.40,.50,.80),bt=[(1,.18,.01),(.02,.62,1),(.80,.88,1)],pk=(.15,.45,1)),
 ruby=dict(R=48,wr=16,body=dict(Base_Color=(.42,.0,.022),Metallic=.45,Roughness=.07,Coat_Weight=1.,Coat_Roughness=.01,Coat_IOR=1.8),film=None,desk=(.022,.001,.010),dr=.12,led=(1,.06,.22),slot=(.03,.001,.008),ch=(.04,.001,.012),world=(.13,.02,.06),key=1000,cap=(.34,.28,.34),bt=[(1,.03,.10),(1,.10,.60),(.80,.80,1)],pk=(1,.1,.35)))[TN]
sky=mat('sky',**TH['body']);sky_p=sky.node_tree.nodes['Principled BSDF']
if TH['film']:
    nt=sky.node_tree;tc=nt.nodes.new('ShaderNodeTexCoord');no=nt.nodes.new('ShaderNodeTexNoise');no.inputs['Scale'].default_value=.42 if TN=='holo' else .28;no.inputs['Detail'].default_value=1.;no.inputs['Distortion'].default_value=1.4;mr=nt.nodes.new('ShaderNodeMapRange');mr.inputs[1].default_value=.28;mr.inputs[2].default_value=.72;mr.inputs[3].default_value=TH['film'][0];mr.inputs[4].default_value=TH['film'][1];nt.links.new(tc.outputs['Object'],no.inputs['Vector']);nt.links.new(no.outputs[0],mr.inputs[0]);nt.links.new(mr.outputs[0],sky_p.inputs['Thin Film Thickness'])
nt=sky.node_tree;tc=nt.nodes.new('ShaderNodeTexCoord');bn=nt.nodes.new('ShaderNodeTexNoise');bn.inputs['Scale'].default_value=.30;bn.inputs['Detail'].default_value=0.;bn.inputs['Distortion'].default_value=.6;bp=nt.nodes.new('ShaderNodeBump');bp.inputs['Strength'].default_value=1.;bp.inputs['Distance'].default_value=dict(black=.20,ice=.30,holo=.55,cobalt=.42,ruby=.42)[TN];nt.links.new(tc.outputs['Object'],bn.inputs['Vector']);nt.links.new(bn.outputs[0],bp.inputs['Height']);nt.links.new(bp.outputs[0],sky_p.inputs['Normal']);nt.links.new(bp.outputs[0],sky_p.inputs['Coat Normal'])
if TN in('holo','ice'):
    cr=nt.nodes.new('ShaderNodeValToRGB');cr.color_ramp.interpolation='B_SPLINE';e=cr.color_ramp.elements;st=[(.0,(.05,.75,1)),(.22,(.30,.20,1)),(.42,(1,.12,.72)),(.60,(.62,.25,1)),(.78,(.05,.85,1)),(1,(.25,1,.75))] if TN=='holo' else [(.0,(.36,.62,.95)),(.3,(.50,.48,.92)),(.55,(.86,.52,.86)),(.8,(.46,.56,.95)),(1,(.40,.80,.92))]
    while len(e)<len(st):e.new(.5)
    for q,(p_,c_) in zip(e,st):q.position=p_;q.color=(*c_,1)
    wn=nt.nodes.new('ShaderNodeTexNoise');wn.inputs['Scale'].default_value=.20;wn.inputs['Detail'].default_value=0.;wn.inputs['Distortion'].default_value=1.1;m2=nt.nodes.new('ShaderNodeMapRange');m2.inputs[1].default_value=.25;m2.inputs[2].default_value=.75;nt.links.new(tc.outputs['Object'],wn.inputs['Vector']);nt.links.new(wn.outputs[0],m2.inputs[0]);nt.links.new(m2.outputs[0],cr.inputs[0]);nt.links.new(cr.outputs[0],sky_p.inputs['Base Color'])
ice=mat('ice',Base_Color=(.75,.80,1),Metallic=1.,Roughness=.06,Thin_Film_Thickness=460.,Thin_Film_IOR=1.7)
desk=mat('desk',Base_Color=TH['desk'],Roughness=TH['dr'],Coat_Weight=.6,Coat_Roughness=.05)
water=mat('water',Base_Color=TH['ch'],Roughness=.2)
ink=mat('ink',Base_Color=(.004,.006,.02),Roughness=.3);slotm=mat('slotm',Base_Color=TH['slot'],Roughness=.25)
seam=mat('seam',Base_Color=tuple(q*.8 for q in TH['ch']),Roughness=.3)
lcd=neon('lcd',TH['led'],1.9)
def screw(x,y,a):
    lathe('sc',[(0,.05),(.055,.05),(.082,.034),(.095,-.03)],chrome,x,y,.30,48)
    for q in(a,a+math.pi/2):
        bpy.ops.mesh.primitive_cube_add(size=1,location=(X(x),Y(y),.352),rotation=(0,0,q));o=bpy.context.object;o.scale=(.11,.024,.02);o.data.materials.append(ink)
def grow(R,d):x0,y0,x1,y1,r=R;return rr(x0-d,y0-d,x1+d,y1+d,r+d)
LAY=dict(desk=dict(S=(12,12,716,628,TH['R']),b=.055,win=(34,92,694,500,TH['wr']),slot=(176,36,694,70,17),tray=(34,528,206,594,33),ch=(232,528,566,594,33),btn=[(67,561),(120,561),(173,561)],br=25,dial=(642,561),dr=44,sc=[],logo=(38,60,.255)),
 app=dict(S=(5,5,1275,855,66),b=.055,win=(28,82,1252,734,26),slot=(262,28,1240,64,18),tray=(28,768,206,830,31),ch=(234,768,1118,830,31),btn=[],br=25,dial=(1196,799),dr=42,sc=[],logo=(112,55,.24)),
 phone=dict(S=(6,8,384,692,TH['R']*.78),b=.045,win=(24,78,366,520,TH['wr']*.85),slot=(132,27,366,59,16),tray=(28,542,184,594,26),ch=(28,620,362,674,27),btn=[(55,568),(106,568),(157,568)],br=22,dial=(326,568),dr=31,sc=[],logo=(26,49,.185)))
if mode in LAY:
    L=LAY[mode];x0,y0,x1,y1,r=L['S'];b=L['b'];q=b*100;holes=[grow(L[k],q) for k in('win','slot','ch','tray')]+[circ(*L['dial'],L['dr']+3+q)]
    if mode!='app':
        bpy.ops.mesh.primitive_plane_add(size=60,location=(0,0,-.62));bpy.context.object.data.materials.append(desk)
    # body: one fat glossy slab, with a clear acrylic skirt under it
    curve('skirt',[grow(L['S'],-q)]+holes,ice,-.36,.05,b,12)
    curve('body',[grow(L['S'],-q-3)]+holes,sky,.30-b-.12,.12,b,16)
    curve('floor',[grow(L['S'],-20)],ink,-.30,.02,0)
    tube('rim',grow(L['S'],-4),.045,chrome,-.12);pass
    for k,c in(('win',.042),('slot',.032),('ch',.040),('tray',.032)):tube(k+'c',grow(L[k],2),c,chrome,.20)
    tube('wl',grow(L['win'],-.5),.013,lcd,.13);tube('chl',grow(L['ch'],-.5),.010,lcd,.13)
    curve('cf',[rr(*L['ch'])],water,-.12,.02,0);curve('sf',[rr(*L['slot'])],slotm,-.10,.02,0)
    curve('tf',[rr(*L['tray'])],seam,-.10,.02,0)
    d=L['dr'];tube('dw',circ(*L['dial'],d+4),.036,chrome,.20);lathe('dp',[(0,-.1),((d+4)/100,-.1)],seam,*L['dial'])
    for i,q in enumerate(L['sc']):screw(*q,.4+i*.7)
    lx,ly,sz=L['logo'];t=bpy.data.curves.new('logo','FONT');t.body='GRAIN';t.font=bpy.data.fonts.load('mich.ttf');t.size=sz;t.extrude=.02;t.offset=0;t.bevel_depth=.006;t.bevel_resolution=6;o=bpy.data.objects.new('logo',t);C.objects.link(o);o.location=(X(lx),Y(ly),.30);t.materials.append(mat('lg',Base_Color=(.95,.97,1),Roughness=.2,Emission_Color=(.9,.95,1),Emission_Strength=.55) if TN!='ice' else mat('lg',Base_Color=(.05,.02,.30),Roughness=.1))
elif mode=='sprites':
    dome=lambda R:[(0,.34*R),(.35*R,.325*R),(.62*R,.27*R),(.82*R,.17*R),(.94*R,.04*R),(R,-.12*R),(R,-.4*R)]
    cs=TH['bt']+[(.0,1,.62),(1,.05,.16)]
    for i,c in enumerate(cs):
        x=70+i*140;gl=mat('g%d'%i,Base_Color=tuple(.25+.75*q for q in c),Transmission_Weight=1.,Roughness=.02,IOR=1.45,Coat_Weight=1.,Coat_Roughness=.01)
        lathe('b',dome(.47),gl,x,70);lathe('bd',[(0,-.02),(.45,-.02)],mat('bd%d'%i,Base_Color=tuple(.05*q for q in c),Roughness=.25,Emission_Color=c,Emission_Strength=.10),x,70)
        tube('bl',circ(x,70,38),.024,neon('n%d'%i,c,2.6),.0);lathe('br',[(.465,-.1),(.485,.05),(.505,.075),(.525,.05),(.53,-.1)],chrome,x,70)
    for i in range(5):
        m=mat('m%d'%i,Base_Color=(.86,.88,1),Metallic=1.,Roughness=.03,Thin_Film_Thickness=(0.,330.,410.,500.,590.)[i],Thin_Film_IOR=1.8)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96,ring_count=48,radius=.30,location=(X(70+i*140),Y(190),.2));o=bpy.context.object;o.data.materials.append(m);[setattr(p,'use_smooth',True) for p in o.data.polygons]
    gun=mat('gun',Base_Color=TH['cap'],Metallic=1.,Roughness=.24,Anisotropic=.85)
    t_=gun.node_tree;tn=t_.nodes.new('ShaderNodeTangent');tn.direction_type='RADIAL';tn.axis='Z';t_.links.new(tn.outputs[0],t_.nodes['Principled BSDF'].inputs['Tangent'])
    for i in range(6):
        x,y=62+i*120,320;a=math.radians(10*i/6);o=lathe('k',[(.44,.30),(.485,.29),(.52,.24),(.53,-.1)],chrome,x,y,0,72*10,72,.016);o.rotation_euler.z=a
        lathe('cap',[(0,.27),(.30,.275),(.36,.285),(.40,.31),(.425,.325),(.445,.30)],gun,x,y);lathe('c2',[(.325,.272),(.335,.284),(.345,.276)],irid,x,y)
# studio: colour comes from what the chrome reflects
def panel(x,y,z,w,h,c,s):
    m=bpy.data.materials.new('p');m.use_nodes=True;n=m.node_tree;n.nodes.clear();e=n.nodes.new('ShaderNodeEmission');e.inputs[0].default_value=(*c,1);e.inputs[1].default_value=s;o_=n.nodes.new('ShaderNodeOutputMaterial');n.links.new(e.outputs[0],o_.inputs[0]);bpy.ops.mesh.primitive_plane_add(size=1,location=(x,y,z));o=bpy.context.object;o.scale=(w,h,1);o.rotation_euler=(V((0,0,0))-V((x,y,z))).to_track_quat('-Z','Y').to_euler();o.data.materials.append(m);o.visible_camera=False
panel(-5,8,6,9,2.6,(1,1,1),9);panel(7,5,5,3,6,(.55,.8,1),6);panel(-9,-2,4,3,8,(.15,.65,1),7);panel(9,-4,4,2,7,TH['pk'],5.5);panel(1,-9,4,10,2,(.6,.25,1),6);panel(1.6,.6,12,.7,16,(1,1,1),2.4);panel(-2.2,0,12,1.6,16,(.8,.92,1),1.3);panel(4.6,0,11,1.6,14,TH['pk'],1.5)
key=bpy.data.lights.new('k','AREA');key.energy=TH['key'];key.size=3.2;key.color=(1,.98,1);ko=bpy.data.objects.new('k',key);C.objects.link(ko);ko.location=(-6,7,9);ko.rotation_euler=(-ko.location).to_track_quat('-Z','Y').to_euler();ko.visible_glossy=False
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(*((.30,.34,.62) if mode=='sprites' and TN!='ice' else TH['world']),1);w.node_tree.nodes['Background'].inputs[1].default_value=1
cd=bpy.data.cameras.new('c');cd.type='ORTHO';cd.ortho_scale=max(LW,LH)/100;co=bpy.data.objects.new('c',cd);C.objects.link(co);co.location=(0,0,20);sc.camera=co
sc.render.engine='CYCLES';sc.cycles.device='CPU';sc.cycles.samples=32 if W<800 else 48;sc.cycles.use_denoising=True;sc.cycles.max_bounces=12;sc.cycles.caustics_refractive=False;sc.render.film_transparent=True;sc.cycles.film_transparent_glass=False
sc.render.resolution_x=W;sc.render.resolution_y=int(W*LH/LW);sc.view_settings.view_transform='Standard';sc.render.image_settings.file_format='PNG';sc.render.image_settings.color_mode='RGBA';sc.render.filepath=f'{TN}_{mode}.png';bpy.ops.render.render(write_still=True)
