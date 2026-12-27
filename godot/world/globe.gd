class_name Globe
extends RefCounted
## Where you are between the poles, in words and on the map (docs/design/SEASONS.md). The land runs over the globe as
## Seasons.latitude() says: the equator 3,500 blocks south of where worlds begin, the pole 5,500 north, and on round. Worlds
## made before 1.3 have none of this, nor have the other dimensions: known() says no there, and nobody mentions it.

const HALF := 180.0 * Seasons.DEGREE                       # from one equator, or one pole, to the next
const EQUATOR := Seasons.HOME * Seasons.DEGREE             # where each kind lies first (z)
const POLE := (Seasons.HOME - 90.0) * Seasons.DEGREE
const CIRCLE := 90.0 - Seasons.TILT                        # the polar circle's latitude: past it the sun may stay up all night
const BELTS := [[0.5, "on the equator"], [15.0, "near the equator"], [28.0, "the warm %s"], [48.0, "the mild %s"], [CIRCLE, "the cold %s"], [87.0, "the far %s"], [91.0, "at the %s pole"]]
const HOT := Color(0.93, 0.62, 0.25)
const MILD := Color(0.56, 0.70, 0.36)
const COLD := Color(0.66, 0.85, 0.96)

static func has(gen: int, dim: String) -> bool:
	return gen >= 4 and dim == Dims.OVER

## you are somewhere with an equator and poles
static func known() -> bool:
	var s := Seasons.current
	return s != null and s.over and s.world != null and s.world.gen_version >= 4

static func lat(z: float) -> float:
	return Seasons.latitude(z, 4)

static func side(latitude: float) -> String:
	return "north" if latitude >= 0.0 else "south"

## "the mild north", "near the equator"
static func belt(latitude: float) -> String:
	for b: Array in BELTS:
		if absf(latitude) < float(b[0]): return String(b[1]) % side(latitude) if String(b[1]).contains("%s") else String(b[1])
	return ""

## "35° north"
static func degrees(latitude: float) -> String:
	var d := roundi(absf(latitude))
	return "%d°" % d if d == 0 else "%d° %s" % [d, side(latitude)]

## the first of a kind (EQUATOR or POLE) you come to going north or south from z
static func next(first: float, z: float, north: bool) -> float:
	var k := (z - first) / HALF
	return first + (ceilf(k) - 1.0 if north else floorf(k) + 1.0) * HALF

## what lies that way: {"name": "The equator", "z", "far"}
static func ahead(z: float, north: bool) -> Dictionary:
	var e := next(EQUATOR, z, north)
	var p := next(POLE, z, north)
	return _mark(e if absf(e - z) < absf(p - z) else p, z)

static func _mark(at: float, z: float) -> Dictionary:
	var l := lat(at)
	return {"name": "The equator" if absf(l) < 1.0 else "The %s pole" % side(l), "z": at, "far": absf(at - z)}

## the lines a map between two z's crosses: {"name", "z", "ink"}
static func lines(from: float, to: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var off := (90.0 - CIRCLE) * Seasons.DEGREE
	for kind: Array in [[EQUATOR, "Equator", HOT], [POLE, "", COLD], [POLE - off, "Polar circle", COLD], [POLE + off, "Polar circle", COLD]]:
		var at := next(kind[0], from, false)
		while at < to:
			out.append({"name": kind[1] if kind[1] != "" else side(lat(at)).capitalize() + " pole", "z": at, "ink": kind[2]})
			at += HALF
	return out

## how warm a latitude is, as a colour
static func ink(latitude: float) -> Color:
	var w := Seasons.lat_warmth(latitude)
	return MILD.lerp(HOT, clampf(w / 0.5, 0.0, 1.0)) if w > 0.0 else MILD.lerp(COLD, clampf(-w / 0.6, 0.0, 1.0))
