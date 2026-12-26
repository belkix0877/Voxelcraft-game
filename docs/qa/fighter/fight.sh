# GODOT=<the engine> fight.sh <name> <tree> <normal|hard> <what> <how often> [dodge 0|1] [seed]; what: "zombie" or a rival "zombie:<rank>:<trait/trait>", several with commas; KIT=first for a stone sword and no armour
n=$1; OUT=${OUT:-/tmp/fights}; mkdir -p $OUT/home_$n; HERE=$(cd $(dirname $0); pwd); cd $2/godot; cp $HERE/fighter.gd fightplay_$n.gd
printf 'extends SceneTree\nvar r\nfunc _initialize() -> void:\n\tawait process_frame\n\tr = load("res://fightplay_%s.gd").new()\n\tr.run(self)\n' $n > fightrig_$n.gd
DIFF=$3 SET=$4 N=$5 DODGE=${6:-0} SEED=${7:-1} HOME=$OUT/home_$n timeout ${T:-280} $GODOT --headless --path . --fixed-fps 60 --audio-driver Dummy -s fightrig_$n.gd > $OUT/$n.txt 2>&1; rm -f fightrig_$n.gd fightplay_$n.gd
