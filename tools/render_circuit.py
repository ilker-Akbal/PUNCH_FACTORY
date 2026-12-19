"""Three new stages in the *same* coordinate space as the local Build 5 model.
Use bpy 4.3 / Python 3.11. Outputs go to an empty, isolated render directory.
The workshop, crane, landscaping, lens and track centreline are shared.
"""
import math,sys
from pathlib import Path
import render_track as m
from render_track import box, ball, cyl, beam, light, white, ink, sun, red, deep, navy, ice, pi, sc
front=(pi/2,0,0)

def glow(c,power):
    shader=m.mat(c).node_tree.nodes.get('Principled BSDF')
    shader.inputs['Emission Color'].default_value=shader.inputs['Base Color'].default_value
    shader.inputs['Emission Strength'].default_value=power

def bulb(x,y,z,r,c):
    cyl(x,y,z,r,.061,c,front,.014)

def grandstand(x,color):
    # Three stepped rows under a striped cantilever canopy.
    y=-1.74
    box(x,y,.14,2.14,1.06,.24,deep,.065,rad=.12)
    for i in range(3):
        cy=y-.365+i*.337
        z=.224+i*.122
        box(x,cy,z,2.09,.359,.214,white if i!=1 else color,.041)
        for j in range(6):
            cx=x-.827+j*.327
            shirt=[red,'189DA4','2850AD',sun,white][(j+i*2)%5]
            cyl(cx,cy,z+.186,.127,.206,shirt,bev=.031)
            ball(cx,cy,z+.349,.129,['FFD0A2','AA6445','FAB87A'][(i+j)%3])
            if (j+2*i)%3==0:
                ball(cx,cy,z+.433,.132,shirt,(1,1,.59))
                box(cx,cy-.106,z+.418,.197,.145,.041,shirt,.012)
    for sign in [-1,1]:
        box(x+sign*.984,y+.455,.824,.083,.093,1.27,ink)
        beam((x+sign*.98,y+.455,.984),(x+sign*.98,y-.26,1.41),.046,ink)
    box(x,y+.037,1.42,2.314,1.087,.116,color,.045,(-.165,0,0))
    for j in range(-2,3):
        box(x+j*.465,y+.038,1.471,.218,1.093,.064,white,.022,(-.165,0,0))
        box(x+j*.465,y-.508,1.464,.218,.095,.156,white,.026)
    box(x,y-.543,1.388,2.26,.061,.05,'FFE39E',.02)

def expand(stage):
    grandstand(-2.75,red)
    # Starting signal with deep hoods and a foot bolted into the grass.
    x=-4.35;y=1.502
    cyl(x,y,.105,.236,.20,deep)
    cyl(x,y,.57,.074,1.112,ink)
    box(x,y,1.415,1.37,.302,.61,navy,.078)
    for j,c in enumerate(['FF3531','FFB925','1AF79F']):
        bulb(x+(j-1)*.411,y-.166,1.404,.19,ink)
        bulb(x+(j-1)*.411,y-.213,1.404,.143,c)
        glow(c,2.5)
    if stage>=3:
        grandstand(2.75,'1587B2')
        for sign in [-1,1]:
            x=sign*5.615;y=.386
            box(x,y,.262,.427,.468,.50,ink,.051)
            cyl(x,y,1.09,.096,1.665,deep)
            box(x,y,2.014,.968,.235,.613,ink,.062)
            for j in [-1,0,1]:
                for row in [-1,1]:
                    bulb(x+j*.286,y-.121,2.016+.134*row,.116,'FFE788')
            if stage==4:
                point((x*.934,y-.49,1.94),77,.56,(1,.65,.32))
    if stage==4:
        # Lamps light physical road, podium and gear. No screen tint filter.
        for i in range(27):
            x=(i-13)*.387
            y=-5.52+max(abs(x)-2.78,0)**2*.161
            cyl(x,y,.14,.066,.186,'FFF09A')
        for sign in (-1,1):
            for i in range(6):
                x=sign*(1.6+i*.496)
                ball(x,1.746,.25,.089,'FFF09A')
        for pos,energy,r,col in [((0,-2.04,1.55),40,.57,(1,.57,.21)),
             ((-1.47,.95,2.01),59,.81,(1,.53,.15)),((2.86,2.83,3.69),80,1,(.15,.53,1)),
             ((0,-5.6,1.36),20,.85,(1,.66,.33)),((-3.62,4.33,5.03),54,1,(1,.31,.09))]:
            point(pos,energy,r,col)
        for c,v in [('FFE788',5.2),('FFE39E',3.6),('FFF09A',6.5),('82D9DF',1.9),('59AABE',1.25)]:
            glow(c,v)
        bg=sc.world.node_tree.nodes['Background']
        bg.inputs[0].default_value=(.068,.095,.34,1)
        bg.inputs[1].default_value=.32
        for obj in sc.objects:
            if obj.type=='LIGHT' and obj.data.type=='AREA':
                obj.data.energy*=.225
                obj.data.color=(.35,.42,1)

def point(pos,power,r,color):
    lamp=m.b.data.lights.new('Lamp','POINT')
    lamp.energy=power;lamp.color=color;lamp.shadow_soft_size=r
    obj=m.b.data.objects.new('Lamp',lamp)
    sc.collection.objects.link(obj);obj.location=pos

def main():
    out=Path(sys.argv[-1]).resolve()
    out.mkdir(parents=True,exist_ok=False)
    m.OUT=out
    m.plate()
    static=set(sc.objects)
    sc.render.threads=6
    sc.cycles.samples=24
    for stage in [2,3,4]:
        m.course(True,stage)
        expand(stage)
        m.render('race_%d'%stage)
        for obj in set(sc.objects)-static:m.b.data.objects.remove(obj,do_unlink=True)

if __name__=='__main__':main()
