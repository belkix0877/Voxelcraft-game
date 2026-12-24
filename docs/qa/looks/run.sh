#!/bin/bash
# Takes the pictures. Usage: run.sh PROJECT_FOLDER OUT_FOLDER PRESET [gl|vk] [WIDTHxHEIGHT] [PARTS]
#   PROJECT_FOLDER: the godot folder of any version, already imported (for an old one: git worktree add, then --import)
#   gl = OpenGL (Medium's renderer), vk = Vulkan, Forward+ (High and up). GODOT = the Godot 4.3 program.
# Works without a graphics card (Xvfb, drawn in software); PARTS runs the spots in that many programs at once.
HERE=$(cd "$(dirname "$0")" && pwd); P=$1; O=$2; PR=$3; DR=${4:-gl}; SZ=${5:-1280x720}; N=${6:-4}
mkdir -p "$O"; O=$(cd "$O" && pwd); LIST=${SPOTS:-$HERE/spots.json}
D="--rendering-driver opengl3 --rendering-method gl_compatibility"
if [ "$DR" = vk ]; then D="--rendering-driver vulkan --rendering-method forward_plus"; [ -f /usr/share/vulkan/icd.d/lvp_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json; fi
names=($(python3 -c "import json,sys,os; o=[x for x in os.environ.get('ONLY','').split(',') if x]; print(' '.join(s['name'] for s in json.load(open(sys.argv[1])) if not o or s['name'] in o))" "$LIST"))
for ((i = 0; i < N; i++)); do
  g=""; for ((k = i; k < ${#names[@]}; k += N)); do g="$g${names[k]},"; done
  [ -z "$g" ] && continue
  T=$(mktemp -d)          # its own home, so nobody's worlds or settings are touched
  ( cd "$P"; OUT=$O PRESET=$PR SPOTS=$LIST ONLY=$g HOME=$T LP_NUM_THREADS=1 xvfb-run -a -s "-screen 0 2560x1600x24" "$GODOT" --audio-driver Dummy --path . $D \
      --resolution "$SZ" --fixed-fps 60 -s "$HERE/run.gd" > "$O/log_$i.txt" 2>&1; rm -rf "$T" ) &
done; wait
grep -h "LOOK\|SCRIPT ERROR" "$O"/log_*.txt
