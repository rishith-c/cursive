"""Fit the bundled MakeHuman targets, then skin in joint space."""
import json
import numpy as np
from capture import ROOT, X, Y, Z, frame, turn, unit, read_bvh


def obj(file):
    groups, vertices = {}, []
    group = groups.setdefault('default', [])
    for line in (ROOT/file).read_text().splitlines():
        if line.startswith('v '):
            vertices.append(list(map(float, line.split()[1:4])))
        if line.startswith('g '):
            group = groups.setdefault(line.split()[1], [])
        if line.startswith('f '):
            group.append(tuple(int(s.split('/')[0])-1 for s in line.split()[1:]))
    return np.asarray(vertices)*.1, groups


vertices, groups = obj('base.obj')
for target, strength in [('caucasian-male-young', 1), ('universal-male-young-maxmuscle-averageweight', .68)]:
    offsets = np.loadtxt(ROOT/(target+'.target'))
    vertices[offsets[:, 0].astype(int)] += offsets[:, 1:]*.1*strength
rig = json.loads((ROOT/'default.mhskel').read_text())
weights = json.loads((ROOT/'default_weights.mhw').read_text())['weights']
joints = {k: vertices[v].mean(0) for k,v in rig['joints'].items()}
heads = {k: joints[b['head']] for k,b in rig['bones'].items()}
tails = {k: joints[b['tail']] for k,b in rig['bones'].items()}
tracks, dt = read_bvh(ROOT/'09_01.bvh')


def retarget(sample):
    p = {name: path[sample] for name, path in tracks.items()}
    # Keep the capture's pelvic roll, counter-rotation and forward lean.
    hips = frame(p['LeftUpLeg']-p['RightUpLeg'], Y)
    torso = frame(p['LeftArm']-p['RightArm'], p['Neck1']-p['Hips'])
    upright = frame(p['HeadTip']-p['Head'], -X) @ frame(Y, -X).T
    rotations = {'root': hips, 'head': turn(X, 7) @ upright}
    for n in range(1, 6):
        mix = (5-n)/4
        r = hips*(1-mix) + torso*mix
        rotations[f'spine0{n}'] = frame(r[:,0], r[:,1])
    for n in range(1, 4):
        rotations[f'neck0{n}'] = turn(X, -4) @ torso
    for side, sign in [('Left',1), ('Right',-1)]:
        s = '.' + side[0]
        def direction(a,b):
            return unit(p[side+b]-p[side+a])
        def rest(part):
            return tails[part+'02'+s]-heads[part+'01'+s]
        for part, start, end in [('upperleg','UpLeg','Leg'), ('lowerleg','Leg','Foot')]:
            r = frame(direction(start,end), X) @ frame(rest(part), X).T
            rotations[part+'01'+s] = rotations[part+'02'+s] = r
        foot = direction('Foot','ToeBase')
        # Transfer the measured metatarsal vector to the thicker shoe last.
        rotations['foot'+s] = frame(foot,X) @ frame(Z-.36*Y,X).T
        upper, lower = direction('Arm','ForeArm'), direction('ForeArm','Hand')
        # Leave room for the extra length of the target's forearm and hand.
        sweep = turn(X, 13*np.clip((-upper[2]-.38)/.34,0,1))
        upper, lower = sweep@upper, sweep@lower
        ru = frame(upper,lower) @ frame(rest('upperarm'),rest('lowerarm')).T
        rl = frame(lower,-upper) @ frame(rest('lowerarm'),-rest('upperarm')).T
        rotations['upperarm01'+s] = rotations['upperarm02'+s] = ru
        rotations['lowerarm01'+s] = rotations['lowerarm02'+s] = rl
        palm = heads['finger3-1'+s] - heads['wrist'+s]
        across = heads['finger2-1'+s] - heads['finger5-1'+s]
        basis = frame(lower,-upper)
        hand = basis @ frame(palm, across).T
        rotations['wrist'+s] = hand
        # The capture has no individual finger articulation. Pose a relaxed
        # grip in the palm frame with opposition of the thumb.
        for digit in range(1,6):
            for joint, bend in enumerate([61,132,182],1):
                key = f'finger{digit}-{joint}'+s
                angle = np.radians(bend+3*(digit-3))
                goal = [np.cos(angle),.055*(3-digit),sign*np.sin(angle)]
                if digit == 1:
                    goal = [( .58,.32,.75),(.91,-.13,.39),(.75,-.65,.1)][joint-1]
                    goal = [goal[0],goal[1],sign*goal[2]]
                rotations[key] = basis @ frame(goal,Y) @ frame(tails[key]-heads[key],across).T
    transforms = {}
    def solve(k):
        if k not in transforms:
            parent = rig['bones'][k]['parent']
            rp, tp = solve(parent) if parent else (np.eye(3), -tails['root'])
            r = rotations.get(k, rp)
            transforms[k] = (r, tp + (rp-r)@heads[k])
        return transforms[k]
    for k in rig['bones']:
        solve(k)
    return transforms


def skin(mesh, transforms):
    out = np.zeros_like(mesh)
    total = np.zeros(len(out))
    for bone, pairs in weights.items():
        if not pairs:
            continue
        ids, w = np.array(pairs).T
        ids = ids.astype(int)
        r, t = transforms[bone]
        out[ids] += (mesh[ids] @ r.T + t)*w[:,None]
        total[ids] += w
    return out / np.maximum(total, 1.e-8)[:,None]
