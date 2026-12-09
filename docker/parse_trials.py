#!/usr/bin/env python3
"""Parse the solution files logged by superquadric-grasping (output/**/test_*.txt) into one
line per trial: name side hand(11) object(11) bounds_constr(12, l/u per row) plane(4)
logged_solution(6) logged_robot_pose(6) logged_time."""
import glob, os, re, sys

root = sys.argv[1]
num = r'[-+]?\d*\.?\d+(?:[eE][-+]?\d+)?'

def vec(line):
    return re.findall(num, line.split('[', 1)[1]) if '[' in line else []

for path in sorted(glob.glob(os.path.join(root, '**', 'test_*.txt'), recursive=True)):
    if 'trajectory' in path:
        continue
    lines = [l.rstrip('\n') for l in open(path)]
    d = {}
    side = 'left' if 'left' in os.path.basename(path) else 'right'
    for i, l in enumerate(lines):
        if l.startswith('Initial'):
            d['hand'] = vec(l)
        elif re.match(r'Final\s+\w+ hand volume pose', l):
            d['sol'] = vec(l)
        elif re.match(r'Final \w+ hand pose', l):
            d['pose'] = vec(l)
        elif l.startswith('t for ipopt'):
            d['t'] = [l.split(':')[1].strip()]
        elif l.startswith('object'):
            d['obj'] = vec(l)
        elif l.startswith('bounds in constrained'):
            bc = []
            for k in range(6):
                bc += re.findall(num, lines[i + 1 + k])
            d['bc'] = bc
        elif l.startswith('plane'):
            pl = []
            k = i
            while len(pl) < 4 and k < len(lines):
                pl += re.findall(num, lines[k])
                k += 1
            d['plane'] = pl[:4]
    need = [('hand', 11), ('obj', 11), ('bc', 12), ('plane', 4), ('sol', 6), ('pose', 6), ('t', 1)]
    if not all(k in d and len(d[k]) == n for k, n in need):
        print('# skip', path, {k: len(d.get(k, [])) for k, _ in need}, file=sys.stderr)
        continue
    name = os.path.relpath(path, root).replace('.txt', '')
    print(name, side, ' '.join(sum((d[k] for k, _ in need), [])))
