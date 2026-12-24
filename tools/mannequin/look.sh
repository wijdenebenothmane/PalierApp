#!/bin/sh
# look.sh <out.png> <per row> <size> pose... : poses the figure and draws it. BLENDER=<path> when it is not on the path.
out=$1; per=$2; size=$3; shift 3
python scene.py work/look.npz "$@" && "${BLENDER:-blender}" -b --factory-startup -P render.py -- work/look.npz "$out" "$size" 24 2>&1 | grep -iE "error|Traceback|line " ; python sheet.py "$out" "$per"
