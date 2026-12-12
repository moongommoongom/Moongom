#!/usr/bin/env python3
"""
Seed sweep: compiles with one fitter seed after another until timing is met
(every setup and hold slack >= 0 in ap_core.sta.summary), then packages that
build. If no seed passes, the build with the best worst slack is packaged and
a warning is printed.

  python sweep.py v59 1 4 5 2 6 8 10 17

Run from the project root (the folder with make_package.py).
Result: output/PCFX_Pocket_<tag>.zip, and output/sweep_results.txt
"""
import os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
FPGA = os.path.join(ROOT, "src", "fpga")
QSF  = os.path.join(FPGA, "ap_core.qsf")
OUTF = os.path.join(FPGA, "output_files")
OUT  = os.path.join(ROOT, "output")


def quartus_sh():
    q = shutil.which("quartus_sh")
    if q:
        return q
    r = os.environ.get("QUARTUS_ROOTDIR")
    if r:
        for p in (os.path.join(r, "bin64", "quartus_sh.exe"), os.path.join(r, "bin64", "quartus_sh")):
            if os.path.exists(p):
                return p
    sys.exit("quartus_sh 를 찾을 수 없습니다. Quartus bin64 를 PATH 에 넣거나 QUARTUS_ROOTDIR 을 설정하세요.")


def set_seed(seed):
    s = open(QSF, encoding="utf-8", errors="replace").read()
    line = "set_global_assignment -name SEED %d" % seed
    s, n = re.subn(r"(?m)^set_global_assignment -name SEED \d+\s*$", line, s)
    if n == 0:
        s += "\n" + line + "\n"
    open(QSF, "w", encoding="utf-8").write(s)


def slacks():
    p = os.path.join(OUTF, "ap_core.sta.summary")
    res = []
    if not os.path.exists(p):
        return res
    typ = None
    for l in open(p, encoding="utf-8", errors="replace"):
        if l.startswith("Type"):
            typ = l.split(":", 1)[1].strip()
        elif l.startswith("Slack") and typ:
            try:
                res.append((float(l.split(":", 1)[1]), typ))
            except ValueError:
                pass
    return res


def main():
    tag = sys.argv[1] if len(sys.argv) > 1 else "build"
    seeds = [int(x) for x in sys.argv[2:]] or [1, 4, 5, 2, 6, 8, 10, 17]
    qsh = quartus_sh()
    os.makedirs(OUT, exist_ok=True)
    report = open(os.path.join(OUT, "sweep_results.txt"), "w", encoding="utf-8")
    best = None
    for seed in seeds:
        print("===== seed %d 컴파일 중 (약 20분) =====" % seed, flush=True)
        set_seed(seed)
        log = os.path.join(OUT, "seed%d.log" % seed)
        with open(log, "w") as lf:
            rc = subprocess.call([qsh, "--flow", "compile", "ap_core"], cwd=FPGA, stdout=lf, stderr=subprocess.STDOUT)
        sl = slacks()
        if rc != 0 or not sl:
            msg = "seed %d: 컴파일 실패 (%s)" % (seed, log)
            print(msg); report.write(msg + "\n"); report.flush()
            continue
        worst, wtyp = min(sl)
        bad = [x for x in sl if x[0] < 0]
        msg = "seed %d: 최악 slack %.3f ns (%s), 미충족 %d개" % (seed, worst, wtyp, len(bad))
        print(msg, flush=True); report.write(msg + "\n"); report.flush()
        rbf = os.path.join(OUT, "seed%d.rbf" % seed)
        shutil.copyfile(os.path.join(OUTF, "ap_core.rbf"), rbf)
        if best is None or worst > best[0]:
            best = (worst, seed, rbf)
        if worst >= 0:
            break
    if best is None:
        sys.exit("모든 seed 컴파일 실패")
    worst, seed, rbf = best
    subprocess.check_call([sys.executable, os.path.join(ROOT, "make_package.py"), tag, rbf])
    if worst >= 0:
        msg = "타이밍 통과: seed %d" % seed
    else:
        msg = "경고: 타이밍을 통과한 seed 가 없습니다. 가장 나은 seed %d (최악 slack %.3f ns) 로 패키지했습니다." % (seed, worst)
    print(msg); report.write(msg + "\n"); report.close()


if __name__ == "__main__":
    main()
