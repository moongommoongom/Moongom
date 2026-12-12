#!/usr/bin/env python3
"""
Packs a Quartus build into an SD-card zip for the Analogue Pocket.

  python make_package.py v57 [file.rbf]

reads   src/fpga/output_files/ap_core.rbf
writes  pkg/Cores/PCFXPort.PCFX/bitstream.rbf_r   (bit-reversed .rbf)
        output/PCFX_Pocket_<tag>.zip              (everything in pkg/)

Unzip the result onto the root of the SD card.
"""
import os, sys, zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
RBF  = os.path.join(ROOT, "src", "fpga", "output_files", "ap_core.rbf")
PKG  = os.path.join(ROOT, "pkg")
OUT  = os.path.join(PKG, "Cores", "PCFXPort.PCFX", "bitstream.rbf_r")

REV = bytes(int("{:08b}".format(i)[::-1], 2) for i in range(256))


def main():
    tag = sys.argv[1] if len(sys.argv) > 1 else "build"
    rbf = sys.argv[2] if len(sys.argv) > 2 else RBF
    data = open(rbf, "rb").read()
    open(OUT, "wb").write(data.translate(REV))
    print("bitstream.rbf_r: %d bytes" % len(data))

    zpath = os.path.join(ROOT, "output", "PCFX_Pocket_%s.zip" % tag)
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for d, _, files in os.walk(PKG):
            for f in sorted(files):
                full = os.path.join(d, f)
                z.write(full, os.path.relpath(full, PKG).replace(os.sep, "/"))
    print("written:", zpath)


if __name__ == "__main__":
    main()
