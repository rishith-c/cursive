"""Run with Blender in background mode. See README for the source manifest."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np
from body import obj, groups, vertices, heads, skin, retarget
from kit import hair, cloth, shoe
from studio import studio, surface, geometry, expose


def build(sample):
    rig = retarget(sample)
    posed = skin(vertices,rig)
    f = np.array(groups['body'])
    x,y,z = vertices[f].mean(1).T
    mask = (y>-.749)&((y>.577)|(y<-.035)|(abs(x)>.256))
    mat = surface('Clay',.36)
    ids, polys = np.unique(f[mask],return_inverse=True)
    geometry('Runner',posed[ids],polys.reshape(-1,4),mat,2)
    eye, faces = obj('high-poly.obj')
    r,t = rig['head']
    for side, sign in [('L',1),('R',-1)]:
        take = eye[:,0]*sign>0
        eye[take] += heads['eye.'+side]-eye[take].mean(0)
    geometry('Eyes',eye@r.T+t,faces['default'],mat)
    hair(rig)
    cloth(posed, True)
    cloth(posed, False)
    mats = [surface('Woven',.3),surface('Foam',.56),surface('Tread',.18)]
    return min([shoe(rig,side,*mats) for side in 'LR'])


args = list(map(int,sys.argv[sys.argv.index('--')+1:]))
height, samples, *poses = args
for sample in poses:
    scene = studio(height,samples)
    low = build(sample)
    clearance = {32:.081,45:0,50:0,71:.067,75:.055}[sample]
    for ob in scene.objects:
        if ob.type == 'MESH' and ob.name != 'Plane':
            ob.location.z = clearance-low
    expose(scene, f'clay-{sample}')
