"""CMU BVH forward kinematics. Y is up, +Z is the direction of travel."""
from pathlib import Path
import numpy as np

ROOT = Path("/private/tmp/cursive-runner")
X, Y, Z = np.eye(3)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1.e-10)


def frame(direction, pole):
    a = unit(direction)
    c = unit(np.cross(a, pole))
    return np.stack([a, np.cross(c, a), c], axis=-1)


def turn(axis, degrees):
    x, y, z = unit(axis)
    k = np.array([[0., -z, y], [z, 0., -x], [-y, x, 0.]])
    t = np.radians(np.asarray(degrees))[..., None, None]
    return np.eye(3) + np.sin(t)*k + (1-np.cos(t))*(k@k)


def read_bvh(path):
    tree, values = path.read_text().split('MOTION')
    lines = values.strip().splitlines()
    data = np.loadtxt(lines[2:])
    assert len(data) == int(lines[0].split()[-1])
    dt = float(lines[1].split()[-1])
    stack, points, rotation = [], {}, {}
    index = 0
    for line in tree.splitlines():
        fields = line.split()
        if not fields:
            continue
        key = fields[0]
        if key in ('ROOT', 'JOINT'):
            joint = fields[1]
        if key == 'End':
            joint = stack[-1] + 'Tip'
        if key == '{':
            parent = stack[-1] if stack else None
            stack.append(joint)
        if key == '}':
            stack.pop()
        if key == 'OFFSET':
            delta = np.array(fields[1:], float)
            if parent:
                points[joint] = points[parent] + rotation[parent] @ delta
                rotation[joint] = rotation[parent].copy()
            else:
                points[joint] = np.tile(delta, (len(data), 1))
                rotation[joint] = np.tile(np.eye(3), (len(data), 1, 1))
        if key == 'CHANNELS':
            for channel in fields[2:]:
                axis = np.eye(3)['XYZ'.index(channel[0])]
                if channel.endswith('position'):
                    points[joint] += data[:, index, None] * axis
                else:
                    rotation[joint] = rotation[joint] @ turn(axis, data[:, index])
                index += 1
    assert index == data.shape[1]
    origin = next(iter(points.values()))
    delta = origin[-1] - origin[0]
    basis = frame(Y, delta)[:, [2, 0, 1]]
    return {j: p @ basis for j, p in points.items()}, dt


if __name__ == '__main__':
    joints, interval = read_bvh(ROOT / '09_01.bvh')
    print(interval, len(next(iter(joints.values()))))
    for name, track in joints.items():
        print(name, track[0].round(2), track[-1].round(2))
