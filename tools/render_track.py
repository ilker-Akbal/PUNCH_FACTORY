"""Source models for the pilot. Run with Blender 4.3 bpy on Python 3.11.
Render each world plate once, with orthographic car poses for the Godot path.
"""
import bpy as b, math, random, sys
from math import sin,cos,pi,atan2
from mathutils import Vector, Matrix
from pathlib import Path
R=Path(__file__).resolve().parents[1]
OUT=R/'assets/track'
OUT.mkdir(exist_ok=True,parents=True)
random.seed(42)
b.ops.wm.read_factory_settings(use_empty=True)
sc=b.context.scene
sc.render.engine='CYCLES'
sc.render.threads_mode='FIXED'
sc.render.threads=10
sc.cycles.samples=30
sc.cycles.use_denoising=True
sc.cycles.max_bounces=4
sc.cycles.diffuse_bounces=2
sc.cycles.glossy_bounces=2
sc.render.film_transparent=True
sc.render.image_settings.color_mode='RGBA'
sc.render.resolution_percentage=100
sc.view_settings.view_transform='AgX'
sc.view_settings.look='AgX - High Contrast'
sc.world=b.data.worlds.new('Sky')
sc.world.use_nodes=True
sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.79,.89,1,1)
sc.world.node_tree.nodes['Background'].inputs[1].default_value=.66
G='23A796'; deep='146373'; navy='132C41'; glass='235270'; ice='82D9DF'
clay='F3754C'; red='EB4536'; sun='FFAF24'; white='FFFCED'; sand='FFD580'
green='97CD56'; jade='43B475'; ink='1F3B50'; road='344A60'
mats={}
def mat(c):
 if c in mats:return mats[c]
 m=b.data.materials.new(c);m.use_nodes=True
 bs=m.node_tree.nodes.get('Principled BSDF')
 bs.inputs['Base Color'].default_value=tuple((int(c[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
 bs.inputs['Roughness'].default_value=.29 if c not in [green,road] else .64
 mats[c]=m
 return m
def obj(name,pos,c,vs,fs,r=0,rot=0):
 mesh=b.data.meshes.new(name);mesh.from_pydata(vs,[],fs);mesh.update()
 o=b.data.objects.new(name,mesh);sc.collection.objects.link(o);o.location=pos
 o.rotation_euler=(0,0,rot) if type(rot) in [float,int] else rot
 o.data.materials.append(mat(c))
 if r:
  m=o.modifiers.new('Fillet','BEVEL');m.width=r;m.segments=4;m.harden_normals=True
  o.modifiers.new('Normals','WEIGHTED_NORMAL')
 return o
def prism(x,y,z,points,h,c,r=0,rot=0,ratio=1.):
 n=len(points)
 vs=[(u*a,v*a,b) for a,b in [(1.,-h/2),(ratio,h/2)] for u,v in points]
 fs=[tuple(reversed(range(n))),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
 return obj('Toy',(x,y,z),c,vs,fs,r,rot)
def box(x,y,z,w,d,h,c,r=.04,rot=0,rad=0,ratio=1.):
 pts=[]
 for i,(u,v) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
  for j in range(10 if rad else 1):
   t=(i+j/9)*pi*.5
   pts.append(((w/2-rad)*u+rad*cos(t),(d/2-rad)*v+rad*sin(t)))
 return prism(x,y,z,pts,h,c,r,rot,ratio)
def cyl(x,y,z,r,h,c,rot=0,bev=.022,ratio=1,n=40):
 return prism(x,y,z,[(r*cos(i*2*pi/n),r*sin(i*2*pi/n)) for i in range(n)],h,c,bev,rot,ratio)
def ball(x,y,z,r,c,scale=(1,1,1)):
 # UV rings
 n=24;vs=[];fs=[]
 for j in range(15):
  v=(j/14-.5)*pi
  for i in range(n):
   u=i*2*pi/n
   vs.append((r*scale[0]*cos(u)*cos(v),r*scale[1]*sin(u)*cos(v),r*scale[2]*sin(v)))
   if j:
    k=(j-1)*n+i;l=(j-1)*n+(i+1)%n
    fs.append((k,l,l+n,k+n))
 o=obj('Round',(x,y,z),c,vs,fs)
 for p in o.data.polygons:p.use_smooth=True
 return o
def beam(a,b2,r,c):
 v=Vector(b2)-Vector(a)
 return cyl(*((Vector(a)+Vector(b2))*.5),r,v.length,c,v.to_track_quat('Z','Y').to_euler(),min(.014,r*.4),n=16)
def light(pos,energy,size,color):
 l=b.data.lights.new("Soft",'AREA');l.shape='DISK';l.size=size;l.energy=energy;l.color=color
 o=b.data.objects.new("Soft",l);sc.collection.objects.link(o);o.location=pos
 o.rotation_euler=(-Vector(pos)).to_track_quat('-Z','Y').to_euler()
light((-7,-7,14),2200,6,(1,.86,.68))
light((5,6,10),1120,5,(1,.92,.77))
light((5,-8,6),414,5,(.67,.84,1))
b.ops.object.camera_add(location=(0,-24,19.325),rotation=(math.acos(.6),0,0))
cam=sc.camera=b.context.object
cam.data.type='ORTHO'
def render(name,w=1440,h=1204,span=14.4):
 sc.render.resolution_x=w;sc.render.resolution_y=h;cam.data.ortho_scale=span
 sc.render.filepath=str(OUT/(name+'.png'))
 b.ops.render.render(write_still=True)
def toy_car():
 # Bearings use the same projection as the track.
 for x in (-.52,.50):
  for sign in [-1,1]:
   y=sign*.437
   for r,d,col,w in [(.255,.0,navy,.205),(.151,.105,white,.049),(.088,.134,sun,.043),(.043,.159,ink,.022)]:
    cyl(x,y+sign*d,.26,r,w,col,(pi/2,0,0),.021)
 box(0,0,.30,1.78,.90,.225,'B12324',.067,rad=.19)
 box(0,0,.483,1.87,.96,.393,red,.109,rad=.242)
 box(-.116,0,.779,1.05,.85,.415,glass,.086,rad=.18,ratio=.74)
 box(-.13,0,.988,.824,.687,.107,red,.048,rad=.148)
 for i in (-1,1):
  box(-.18,.40*i,.779,.076,.048,.36,clay,.014,(i*.26,0,0))
  box(.36,.49*i,.696,.14,.145,.114,red,.046)
  box(.897,.259*i,.48,.109,.209,.135,'FFF4A5',.04)
  box(-.908,.256*i,.48,.085,.179,.097,sun,.02)
  for x,w,z in [(-.13,.70,1.046),(.62,.43,.684),(-.757,.205,.684)]:
   box(x,i*.094,z,w,.122,.013,white,.004)
 box(.928,0,.324,.065,.361,.094,ink,.021)
 box(-.802,0,.764,.165,.935,.11,'FF5A3A',.045)
 for y in [-.26,.26]:box(-.805,y,.663,.08,.063,.161,navy,.01)
 b.context.view_layer.update()
 items=[(o,o.matrix_basis.copy()) for o in sc.objects if o.type=='MESH']
 for o,_ in items:o.visible_shadow=True
 # Use individual renders with a fixed centre and no cross-pose lighting.
 sc.cycles.samples=18;cam.location.z=18.35
 for j in range(48):
  for o,local in items:o.matrix_world=Matrix.Rotation(j*pi/24,4,'Z')@local
  sc.render.film_transparent=True
  render('car%02d'%j,192,192,2.5)

def tree(x,y,s=1,t='38B98B'):
 cyl(x,y,.34*s,.122*s,.68*s,'AA6644')
 ball(x,y,.72*s,.52*s,t,(.92,.9,1.11));ball(x-.11*s,y-.064*s,1.15*s,.377*s,t)
 ball(x-.16*s,y-.34*s,1.18*s,.083*s,'CBEE76')
def cargo(x,y,z=0,k=1):
 box(x,y,z+.34*k,.76*k,.72*k,.68*k,'E8A04E',.058)
 box(x,y,z+.35*k,.185*k,.733*k,.691*k,sand,.012)
 box(x+.20*k,y-.369*k,z+.294*k,.208*k,.025,.115*k,white,.008)
def plant(x,y,s=1):
 for i in range(4):
  a=i*1.57
  ball(x+.155*s*cos(a),y+.142*s*sin(a),.145*s,s*.185,['62B552','44AA65','B6DE4C','5BB94E'][i],(1,1,1.3))
def cone(x,y):
 box(x,y,.035,.471,.471,.07,'E85323',.024,rad=.07)
 cyl(x,y,.263,.195,.423,'FC6127',bev=.012,ratio=.24)
 cyl(x,y,.273,.150,.117,white,bev=.006,ratio=.716)
def plate():
 box(0,0,-.648,13.45,12.4,.44,deep,.136,rad=2.39)
 box(0,0,-.427,13.57,12.56,.29,'F3B25D',.097,rad=2.44)
 box(0,0,-.254,13.60,12.62,.362,'50AA62',.102,rad=2.46)
 box(0,0,-.11,13.61,12.66,.22,green,.085,rad=2.48)
 # Front studs and recessed metal badge
 for x in [-3.92,-3.35,3.35,3.92]:
  cyl(x,-6.21,-.645,.091,.08,sun,(pi/2,0,0))
 box(0,-6.29,-.472,2.92,.164,.465,navy,.07)
 for x in [-1.22,1.22]:cyl(x,-6.384,-.467,.087,.042,white,(pi/2,0,0))
 for x in range(-3,4):box(x*.275,-6.384,-.465,.148,.04,.216,sun,.012,(0,.43,0))
 for x,y,s,c in [(-5.70,3.4,1.35,jade),(-4.92,4.67,1.28,'319B76'),(-5.73,2.26,1.06,'89CB45'),(5.80,3.05,1.19,jade),(5.25,4.93,1.26,'68B94A'),(1.14,5.48,1.59,'27A88B'),(1.85,5.04,.91,jade),(5.99,1.68,.80,'AFD341'),(-6.07,1.08,.75,'1B9678')]:tree(x,y,s,c)
 for x,y in [(-5.4,.82),(-4.78,1.2),(-6.16,1.93),(6,.83),(5.33,1.38),(5,-4.62),(-4.91,-4.56),(2.89,2.79),(2.43,-5.69),(-3.11,-5.63)]:plant(x,y,1.1)
 for x,y in [(-4.4,-5.06),(3.25,-5.62),(-2.35,-5.82),(4.64,1.52),(5.68,.5),(-5.63,.41),(-4.26,1.06)]:
  for i in range(3):
   a=i*2.094
   ball(x+.155*cos(a),y+.162*sin(a),.094,.087,[sun,white,white][i])
 # Factor building set slightly in perspective, with two stacks.
 box(-1.91,3.94,.094,5.79,3.36,.188,ink,.077,rad=.31)
 box(-1.95,3.97,1.086,5.52,2.94,1.94,'46C4BE',.091,rad=.13)
 box(-1.95,3.94,.405,5.566,2.99,.315,deep,.059)
 box(-1.95,3.942,1.983,5.672,3.08,.247,white,.049)
 for i in range(3):
  x=-4.725+1.85*i
  shapes=[(0,0),(1.84,0),(1.84,.848)]
  prism(x,3.94,2.07,shapes,2.913,clay,.017,(pi/2,0,0))
  box(x+.917,3.928,2.568,2.137,3.165,.153,red,.041,(0,-.43,0))
  for j in range(6):
   box(x+.917,2.55+.55*j,2.645,2.035,.064,.06,'FF8B56',.023,(0,-.43,0))
  for j in range(3):
   box(x+1.385+.136*j,2.459,2.341,.072,.04,.269,white,.01)
 for x,z in [(-3.86,4.53),(-2.76,4.09)]:
  cyl(x,4.977,(z+2.4)/2,.346,z-2.4,clay,ratio=.82)
  for zz,c,r,h in [(z-.206,white,.345,.291),(z-.701,white,.349,.218),(z,red,.412,.166),(z+.084,ink,.276,.034)]:
   cyl(x,4.977,zz,r,h,c)
 for x in [-3.989,-2.974,.226]:
  box(x,2.448,1.239,.815,.144,1.011,white,.057)
  box(x,2.347,1.249,.669,.088,.866,glass,.039)
  for dx in [-.16,.16]:
   for zz in [.999,1.435]:box(x+dx,2.287,zz,.246,.036,.341,ice if dx<0 else '59AABE',.018)
  box(x,2.269,.692,.93,.274,.14,sun,.034)
 # Wide rolling door
 box(-1.349,2.315,1.04,2.11,.34,1.982,deep,.11)
 box(-1.349,2.122,.999,1.813,.116,1.69,navy,.048)
 for i in range(3):box(-1.349,2.028,1.719-i*.107,1.746,.084,.095,'446881',.024)
 for x in [-2.35,-.353]:
  box(x,2.113,.939,.151,.183,1.801,sun,.03)
  for i in range(3):box(x,2.012,.415+.294*i,.141,.041,.144,ink,.008)
 box(-1.35,2.082,1.965,2.325,.564,.166,sun,.058)
 box(-1.35,1.83,.127,1.79,.825,.107,'A6BAB0',.022,(.162,0,0))
 # Gear badge
 for i in range(10):
  a=i*pi/5
  box(-1.35+.398*sin(a),1.898,2.529+.398*cos(a),.155,.145,.214,white,.024,(0,a,0))
 for r,c,y in [(.415,white,1.882),(.299,deep,1.791),(.144,sun,1.724)]:cyl(-1.35,y,2.529,r,.133,c,(pi/2,0,0))
 for x in [-3.917,-3.147]:cargo(x,1.926,k=.86)
 cargo(-3.57,1.93,.58,.74)
 for t in range(3):
  box(4.18,2.085+.36*t,.045,.83,.266,.084,'F5D695',.031,rad=.055)
 for x in [2.39,2.78,3.17]:
  box(x,4.95,.244,.215,.179,.492,white,.035)
 box(2.78,4.861,.325,1.013,.12,.122,white,.021)
 # Overhead hoist. Its hanging cargo is animated in Godot.
 x=4.188;y=3.785
 box(x,y,.151,1.547,1.542,.309,ink,.07)
 box(x,y,.374,1.351,1.327,.25,sun,.067)
 for u in [-.39,.39]:
  for v in [-.39,.39]:
   box(x+u,y+v,1.991,.147,.145,3.1,sun,.035)
 for i in range(4):
  z=.571+i*.695
  box(x,y,z,1,1,.108,'EC7629',.016)
  for j in [-1,1]:
   u=.38 if i%2 else -.38
   beam((x-u,y+.39*j,z),(x+u,y+.39*j,z+.689),.066,sun)
   beam((x+.39*j,y-u,z),(x+.39*j,y+u,z+.689),.063,sun)
 cyl(x,y,3.313,.747,.248,ink)
 box(x,y,3.594,1.504,1.311,.326,sun,.054)
 box(x+.062,y,4.094,1.097,1.079,.847,deep,.129)
 box(x+.086,y-.353,4.151,.934,.519,.601,glass,.073)
 box(x+.086,y-.631,4.194,.756,.046,.374,ice,.016)
 box(x+.056,y,4.523,1.255,1.226,.189,sun,.049)
 box(3.571,y,4.871,4.932,.743,.585,sun,.08)
 box(5.595,y,4.591,.719,1.016,.816,ink,.066)
 for i in range(7):
  x1=1.433+.542*i
  box(x1,y-.383,4.869,.451,.051,.325,'BB5A23',.021)
  box(x1,y-.423,4.871,.067,.048,.52,sand,.009,(0,.924*(-1)**i,0))
 box(1.639,y,4.55,.604,.749,.252,navy,.035)
 for x1 in [1.30,1.91,2.59]:cargo(x1,3.163,0,.79)
 cargo(2.26,3.197,.535,.746)
 # Low timber fences
 for u in [-1,1]:
  for k in range(4):box(u*(2.97+.402*k),-5.33,.246,.168,.148,.482,white,.046)
  box(u*3.575,-5.395,.31,1.569,.124,.127,white,.027)

def course(built,stage=1):
 # Path coordinates shared with TrackWorld. Equal arc length.
 R=2.56;A=2.65;Y=-1.8
 L=4*A+2*pi*R
 def pos(s,k=0):
  s=(s+A)%L
  if s<2*A:return (A-s,Y-R-k)
  s-=2*A
  if s<pi*R:return (-A-(R+k)*sin(s/R),Y-(R+k)*cos(s/R))
  s-=pi*R
  if s<2*A:return (-A+s,Y+R+k)
  s-=2*A
  return (A+(R+k)*sin(s/R),Y+(R+k)*cos(s/R))
 def strip(lo,hi,z,c,start=0,end=L,steps=180):
  v=[];f=[]
  for i in range(steps+1):
   s=start+(end-start)*i/steps
   for k in [lo,hi]:v.append((*pos(s,k),z))
   if i:f.append((2*i-2,2*i,2*i+1,2*i-1))
  obj('Stripe',(0,0,0),c,v,f)
 if not built:
  strip(-.96,.96,.012,'84BD55')
  for i in range(44):
   for x in [-.826,.826]:strip(x-.055,x+.055,.018,'FFF9C2',i*L/44,(i+.655)*L/44,5)
  for i in [1.8,4.35,6.1,8.4,13.56,15.6,18.2,21.3,24.5]:cone(*pos(i,.08))
  for x in [-.55,.55]:box(x,-4.36,.21,.131,.146,.435,deep,.016)
  box(0,-4.36,.395,1.5,.159,.313,white,.026)
  for i in range(-2,3):box(i*.271,-4.453,.397,.143,.036,.319,clay,.01,(0,.51,0))
 else:
  strip(-1,1,.02,navy)
  strip(-.927,.927,.03,road)
  for i in range(74):
   for k in [-.867,.867]:strip(k-.089,k+.089,.044,red if i%2 else white,i*L/74,(i+1)*L/74,6)
  for k in [-.72,.72]:strip(k-.029,k+.029,.045,white)
  for i in range(1,32):strip(-.039,.039,.047,white,(i-.28)*L/32,(i+.28)*L/32,5)
  for j in range(3):
   for i in range(10):
    box((j-1)*.153,Y-R+(i-4.5)*.153,.053,.153,.153,.012,white if (i+j)%2 else '142735',0)
  for i in range(3):
   for v in [-1,1]:
    x=1.11+i*.76+.257*v
    for j in [-1,1]:box(x,Y-R+.326*v+j*.177,.054,.211,.04,.02,white,0)
    box(x-.105,Y-R+.326*v,.054,.039,.382,.02,white,0)
  for u in [-1,1]:
   for i in range(4):
    x=u*(2.23+i*.263)
    cyl(x,-2.69,.111,.157,.25,white if i%2 else red,bev=.03)
    cyl(x,-2.69,.236,.084,.015,ink,bev=.005)
 # central green with landscaping, finish flag and trophy star
 for x in [-1,1]:
  if stage>=3 or (stage>=2 and x<0):continue
  tree(3.452*x,-1.88,.95,'33AA78' if x>0 else '53B35A')
  tree(x*2.697,-1.53,.745,'B4D944')
  plant(x*1.6,-2.07,.94)
  for i in range(4):ball(x*(1.68+.179*i),-2.39,.091,.095,white if i%2 else sun)
 if built:
  cyl(0,-1.75,.105,.981,.19,deep)
  cyl(0,-1.75,.227,.837,.115,white)
  pts=[(.644*cos(pi/2+j*pi/5)*(.54 if j%2 else 1),.644*sin(pi/2+j*pi/5)*(.54 if j%2 else 1)) for j in range(10)]
  prism(0,-1.89,.783,pts,.184,sun,.053,(1.21,0,0))
  for u in [-1,1]:
   beam((u*.54,-1.596,.144),(u*.953,-1.596,1.43),.046,ink)
   ball(u*.953,-1.596,1.43,.079,sun)
   for i in range(4):
    for j in range(3):
     box(u*(.867+.141*i+.044*j),-1.60,1.013+.138*j,.145,.064,.14,white if (i+j)%2 else navy,0,(0,.311*u,0))
 else:
  for x in [-.54,.54]:cargo(x,-1.509)
  cargo(0,-1.49,.66,.84)
if __name__=='__main__':
 if 'cars' in sys.argv: toy_car()
 else:
  plate()
  static=set(sc.objects)
  for built in (False,True):
   if ('before' in sys.argv and built) or ('after' in sys.argv and not built):continue
   course(built)
   if 'preview' in sys.argv:
    sc.cycles.samples=4;render(str(R/'build/b5'/('test'+str(int(built)))),720,602)
   else:render('circuit' if built else 'site')
   for o in set(sc.objects)-static:b.data.objects.remove(o,do_unlink=True)
