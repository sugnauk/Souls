extends RefCounted
## Shared game state: hit-stop, camera shake and punch, the Night Box sphere, the sun,
## the current mode (title or play), and handles to the main scene, sound and effects.

static var hitstop: int = 0          # frames left where fighters freeze on impact
static var shake: float = 0.0        # camera shake strength, decays over time
static var kick: Vector3 = Vector3.ZERO  # camera punch offset, springs back
static var zoom: float = 0.0         # camera zoom-in punch in degrees of FOV, springs back
static var night_radius: float = 0.0 # radius of the Night Box sphere (0 = closed)
static var night_center: Vector3 = Vector3.ZERO
static var sun_dir: Vector3 = Vector3.UP  # points TOWARD the sun
static var mode: String = "title"    # "title" or "play"
static var cam_mode: String = "title" # "title", "play" or "rest"
static var main = null               # the main scene
static var sfx = null                # procedural sound player
static var fx = null                 # one-shot visual effects


static func in_night(p: Vector3) -> bool:
	return night_radius > 0.05 and p.distance_to(night_center) <= night_radius


static func play(sound: String, vol_db: float = 0.0, pitch_var: float = 0.06, pitch: float = 1.0) -> void:
	if sfx != null:
		sfx.play(sound, vol_db, pitch_var, pitch)


## Push the camera along `dir` and zoom it in a little: the core of a hit feeling strong.
static func punch(dir: Vector3, amount: float, zoom_amount: float = 0.0) -> void:
	dir.y = 0.0
	if dir.length() > 0.001:
		kick += dir.normalized() * amount
	zoom = maxf(zoom, zoom_amount)


static func rumble(weak: float, strong: float, duration: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		Input.start_joy_vibration(pads[0], weak, strong, duration)
