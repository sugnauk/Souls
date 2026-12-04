extends RefCounted
## Shared game state for the prototype: hit-stop, camera shake, the Night Box sphere and the sun.

static var hitstop: int = 0          # frames left where fighters freeze on impact
static var shake: float = 0.0        # camera shake strength, decays over time
static var night_radius: float = 0.0 # radius of the Night Box sphere (0 = closed)
static var night_center: Vector3 = Vector3.ZERO
static var sun_dir: Vector3 = Vector3.UP  # points TOWARD the sun
static var main = null  # the main scene (untyped so its custom methods can be called)


static func in_night(p: Vector3) -> bool:
	return night_radius > 0.05 and p.distance_to(night_center) <= night_radius
