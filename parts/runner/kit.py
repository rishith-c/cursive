"""Original running kit. Distances in metres in the body's Y-up frame."""
import numpy as np
from capture import X, Y, Z, unit
from body import heads, vertices, groups
from studio import geometry, surface


def strips(n, rows, close=True):
    return [(i*n+j, i*n+(j+1)%n, (i+1)*n+(j+1)%n, (i+1)*n+j)
            for i in range(rows-1) for j in range(n if close else n-1)]


def cord(name, lines, mat, radius, axis=Y, sides=7):
    pts, polys = [], []
    for line in lines:
        tangents = unit(np.gradient(line, axis=0))
        u = unit(np.cross(tangents,axis))
        v = np.cross(tangents,u)
        a = np.arange(sides)*2*np.pi/sides
        ring = u[:,None,:]*np.cos(a)[None,:,None]+v[:,None,:]*np.sin(a)[None,:,None]
        offset = len(pts)
        pts.extend((line[:,None,:]+np.asarray(radius).reshape(-1,1,1)*ring).reshape(-1,3))
        polys.extend(tuple(offset+j for j in f) for f in strips(sides,len(line)))
    geometry(name, pts, polys, mat)


def shoe(rig, side, upper, sole, trim):
    k = 'foot.'+side
    r, t = rig[k]
    origin = heads[k] @ r.T + t
    # Last sections from heel to toe, including the rocker of the sole.
    last = .001*np.array([
        [-80,  5,-87,-59,-54], [-75,24,-92,-53,-38], [-65,38,-98,-51,  7],
        [-48, 45,-102,-54,24], [-17,46,-104,-59,12], [15,43,-105,-61,3],
        [42, 41,-103,-64,14], [65,44,-102,-67,20], [95,50,-104,-70,-8],
        [119,56,-105,-72,-26], [143,59,-105,-74,-35], [175,54,-100,-76,-39],
        [201,43,-88,-69,-42], [214,29,-76,-61,-46], [220,13,-64,-58,-51],
        [222,2,-58,-57,-56]])
    def loft(name, mat, outline):
        vs = []
        for z,width,bottom,seam,top in last:
            for x,h in outline:
                y = seam+h*(top-seam if h>0 else seam-bottom)
                vs.append((x*width,y,z))
        n = len(outline)
        fs = strips(n,len(last))
        fs.extend([tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))])
        mesh = np.array(vs)@r.T+origin
        geometry(name, mesh, fs, mat, 2)
        return mesh[:,1].min()
    floor = loft('Rocker',sole,[(1,0),(.96,.04),(-.96,.04),(-1,0),(-1.04,-.36),
        (-1,-.44),(-1.05,-.51),(-1.03,-.93),(-.96,-1),(.96,-1),(1.03,-.93),
        (1.05,-.51),(1,-.44),(1.04,-.36)])
    loft('Rubber',trim,[(1,-.9),(-1,-.9),(-1,-1.03),(-.91,-1.08),(.91,-1.08),(1,-1.03)])
    loft('Knit',upper,[(.96,-.1),(.94,.47),(.62,.91),(.35,1.02),(-.35,1.02),
                       (-.62,.91),(-.94,.47),(-.96,-.1)])
    lines = []
    for z in np.linspace(.065,.123,6):
        for sign in [-1,1]:
            a = np.linspace(-1,1,9)
            zz = z + sign*.005*a
            yy = np.interp(zz,last[:,0],last[:,4])+.002-.011*a*a
            lines.append(np.stack([.026*a,yy,zz],axis=1)@r.T+origin)
    cord('Laces', lines, sole, .003, r@Y)
    # The ankle cuff is aligned with the shin rather than the rotating last.
    leg = rig['lowerleg02.'+side][0]
    a = np.arange(40)*np.pi/20
    rings = []
    for h,rx,rz in [(-.048,.023,.031),(-.012,.037,.044),(.018,.036,.042),
                    (.051,.032,.039),(.068,.032,.038),(.07,.034,.04),
                    (.084,.034,.04),(.085,.032,.039)]:
        ring = np.stack([rx*np.sin(a),h+0*a,rz*np.cos(a)-.004],axis=1)
        rings.extend(ring@leg.T+origin)
    geometry('Sock',rings,strips(40,8),sole,1,.002)
    return floor-.002


def hair(rig):
    # Build a swept crop as overlapping, tapered locks, following the cranium.
    rng = np.random.default_rng(17)
    r,t = rig['head']
    def scalp(a,b,h):
        return np.stack([(.078+h)*np.sin(a)*np.sin(b),
                         .823+(.111+h)*np.cos(b),
                         .056+(.106+h)*np.cos(a)*np.sin(b)],axis=-1)@r.T+t
    def edge(a):
        return 1.58-.49*np.cos(a)+.16*np.cos(2*a)+.04*np.sin(7*a)
    a = np.arange(96)[None,:]*np.pi/48
    b = np.linspace(.001,1,28)[:,None]*edge(a)
    cap = scalp(a,b,.002+.013*np.cos(b/1.6)**2)
    mat = surface("Graphite",.155)
    geometry("Crop",cap.reshape(-1,3),[f[::-1] for f in strips(96,28)],mat,1,.002)
    lines = []
    for j in range(2900):
        az = rng.uniform(-np.pi,np.pi)
        length = rng.uniform(.28,.58)
        s = np.linspace(0,1,9)
        start = rng.uniform(.04,edge(az))
        angle = az+.45*s*np.sin(az)+.18*s
        polar = start - length*s*np.cos(az)
        h = .002+(.013+rng.uniform(-.001,.003))*np.cos(polar/1.6)**2
        wave = .0018*np.sin(s*np.pi)
        line = scalp(angle,polar,h+wave)
        line += (s**2)[:,None]*np.array([.002,.001,-.006]) @ r.T
        lines.append(line)
    cord("Locks",lines,mat,[.0006,.0012,.0013,.0013,.0012,.001,.0008,.0004,.0001],r@Y,4)


def refine(v,f):
    """Split quads for folds. Smooth the cut edges along their hems."""
    n = len(v)
    edges = np.stack([f,np.roll(f,-1,axis=1)],axis=-1).reshape(-1,2)
    e, ids, count = np.unique(np.sort(edges,axis=1),axis=0,return_inverse=True,return_counts=True)
    mids = ids.reshape(f.shape)+n
    centers = np.broadcast_to(np.arange(len(f))[:,None]+n+len(e),f.shape)
    new_faces = np.stack([f,mids,centers,np.roll(mids,1,axis=1)],axis=2).reshape(-1,4)
    pts = np.concatenate((v,v[e].mean(1),v[f].mean(1)))
    for pairs in [e,e[count==1]]:
        a,b = np.vstack([pairs,pairs[:,::-1]]).T
        sums = np.zeros_like(v)
        np.add.at(sums,a,v[b])
        pts[a] = v[a]*.54+.46*sums[a]/np.bincount(a)[a,None]
    return pts,new_faces


def cloth(posed, top):
    faces = np.array(groups['helper-tights'])
    x,y,z = vertices[faces].mean(1).T
    x = abs(x)
    if top:
        use = (y>.14)&(x<.305)&(y<.676-.049*np.clip((z-.03)*12,0,1)*(x<.082))
    else:
        use = (y>-.115+.036*(x/.2)**4)&(y<.21)&(x<.28)
    ids,f = np.unique(faces[use],return_inverse=True)
    f = f.reshape(-1,4)
    data = np.hstack([vertices[ids],posed[ids]])
    for _ in range(2):
        data,f = refine(data,f)
    x,y,z = data[:,:3].T
    v = data[:,3:].copy()
    a,b,c,d = v[f].transpose(1,0,2)
    normal = np.zeros_like(v)
    np.add.at(normal,f,np.cross(c-a,d-b)[:,None,:])
    normal = unit(normal)
    sin = np.sin
    if top:
        theta = np.arctan2(x,z-.03)
        drape = np.clip((.57-y)*4,0,1)
        fold = 7*theta + 14*y + 1.4*sin(9*y+theta)
        offset = (.008 + .019*drape + .004*sin(fold) + .002*sin(2*fold+1.4)
                  + .003*sin(4*theta-31*y)*drape)
        offset *= np.clip((.698-y)*14,.36,1)
        hem = np.clip((.254-y)*14,0,1) * (abs(x)<.21)
        v[:,1] += hem*(y-.14+.012*sin(theta)-v[:,1])
        normal[:,1] *= 1-hem
    else:
        theta = np.arctan2(abs(x)-.104,z-.025)
        offset = (.015+.006*sin(9*theta+14*y+sin(y*17))+.003*sin(17*theta-21*y)+
                  .002*sin(65*y+9*theta)) * np.clip((.225-y)*8,.3,1)
        offset *= np.clip(abs(x)*20+.25,.45,1)
    v += offset[:,None]*normal
    mat = surface("Jersey" if top else "Ripstop",.46 if top else .25)
    geometry("Tee" if top else "Split shorts", v, f, mat, 1, .002)
    edges = np.stack([f,np.roll(f,-1,axis=1)],axis=-1).reshape(-1,2)
    e,count = np.unique(np.sort(edges,axis=1),axis=0,return_counts=True)
    # Hem piping follows the cut perimeter.
    neighbours = {}
    for a,b in e[count==1]:
        neighbours.setdefault(a,[]).append(b)
        neighbours.setdefault(b,[]).append(a)
    lines = []
    while neighbours:
        a = next(iter(neighbours))
        path = [a]
        while a in neighbours:
            candidates = neighbours.pop(a)
            a = next((b for b in candidates if b in neighbours),path[0])
            path.append(a)
        if len(path)>5:
            lines.append(v[path])
    cord('Binding',lines,mat,.0022)
