#!/usr/bin/env python3
"""Summarise docker/bench output per object and compare with Table III of the paper."""
import statistics as st, sys

PAPER = {'cat': (85, 1.15), 'ladybug': (90, 1.89), 'lettuce': (90, 1.72), 'turtle': (85, 1.50)}
ALIAS = {'ldaybug': 'ladybug', 'lattuce': 'lettuce', 'turtl': 'turtle'}

rows = []
for l in open(sys.argv[1]):
    p = l.split()
    if len(p) != 12 or p[0] == 'trial':
        continue
    rows.append(p)

def obj(name):
    b = name.split('/')[-1].replace('test_right_', '').replace('test_left', 'config').replace('test_right', 'config')
    b = b.rstrip('0123456789')
    return ALIAS.get(b, b)

groups = {}
for r in rows:
    groups.setdefault(obj(r[0]), []).append(r)

print('object  n  solved  constr_ok(ours/logged)  t_ours_mean  t_logged_mean  t_paper  succ_paper  '
      'cost_ours_med  cost_logged_med  dpos_mm_med  drot_deg_med  same_pose(<5mm,<5deg)')
tot = solved = ok = 0
for k in sorted(groups):
    g = groups[k]
    n = len(g)
    s = sum(1 for r in g if r[2] == '0')
    c = sum(1 for r in g if r[8] == '1')
    cl = sum(1 for r in g if r[9] == '1')
    to = st.mean(float(r[4]) for r in g)
    tl = st.mean(float(r[5]) for r in g)
    co = st.median(float(r[6]) for r in g)
    cg = st.median(float(r[7]) for r in g)
    dp = st.median(float(r[10]) for r in g)
    dr = st.median(float(r[11]) for r in g)
    same = sum(1 for r in g if float(r[10]) < 5 and float(r[11]) < 5)
    ps, pt = PAPER.get(k, ('-', '-'))
    print('{:8s} {:2d}  {:2d}/{}  {:2d}/{:2d}  {:6.2f}  {:6.2f}  {}  {}  {:.2e}  {:.2e}  {:6.1f}  {:6.1f}  {}/{}'.format(
          k, n, s, n, c, cl, to, tl, pt, ps, co, cg, dp, dr, same, n))
    tot += n; solved += s; ok += c
allt = [float(r[4]) for r in rows]
allt_l = [float(r[5]) for r in rows]
print('[bench] all: {}/{} solved, {}/{} constraints satisfied; time ours mean {:.2f} s (median {:.2f}, max {:.2f}), '
      'logged mean {:.2f} s (median {:.2f}, max {:.2f})'.format(solved, tot, ok, tot, st.mean(allt), st.median(allt),
      max(allt), st.mean(allt_l), st.median(allt_l), max(allt_l)))
print('BENCH: PASS' if tot > 0 and solved >= 0.9 * tot and ok >= 0.9 * tot else 'BENCH: FAIL')
