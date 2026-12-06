extends RefCounted
## Time of day, sky, sun and fog — the lighting authority for the whole game.
##
## One service owns every lighting parameter so a district cannot drift out of the world's
## palette, and so the night readability work (Mandate 26) has a single place to be tuned and
## a single place to be tested. Presets are keyed to the reference city's climate: a humid,
## overcast-tropical day with a short sharp evening, not a temperate four-season sky.

## Key light, ambient, fog and sky per period. Values are the result of matching a street
## against the owner's reference screenshots, not of a default preset.
const PERIODS := {
	"predawn": {
		"sun_energy": 0.0, "sun_color": Color(0.45, 0.52, 0.70), "sun_angle": 8.0,
		"ambient_energy": 0.30, "ambient_color": Color(0.16, 0.20, 0.30),
		"sky_top": Color(0.04, 0.06, 0.11), "sky_horizon": Color(0.10, 0.12, 0.18),
		"fog_color": Color(0.07, 0.09, 0.13), "fog_density": 0.0016,
		"exposure": 1.25, "lit_ratio": 0.55,
	},
	"dawn": {
		"sun_energy": 1.05, "sun_color": Color(1.0, 0.72, 0.50), "sun_angle": 14.0,
		"ambient_energy": 0.55, "ambient_color": Color(0.34, 0.34, 0.42),
		"sky_top": Color(0.26, 0.28, 0.40), "sky_horizon": Color(0.78, 0.62, 0.48),
		"fog_color": Color(0.55, 0.50, 0.48), "fog_density": 0.0012,
		"exposure": 1.10, "lit_ratio": 0.30,
	},
	"day": {
		"sun_energy": 1.55, "sun_color": Color(1.0, 0.96, 0.90), "sun_angle": 52.0,
		"ambient_energy": 0.62, "ambient_color": Color(0.52, 0.54, 0.56),
		"sky_top": Color(0.30, 0.40, 0.50), "sky_horizon": Color(0.74, 0.76, 0.74),
		"fog_color": Color(0.66, 0.68, 0.67), "fog_density": 0.0007,
		"exposure": 0.75, "lit_ratio": 0.0,
	},
	"dusk": {
		"sun_energy": 1.15, "sun_color": Color(1.0, 0.55, 0.30), "sun_angle": 12.0,
		"ambient_energy": 0.48, "ambient_color": Color(0.36, 0.30, 0.34),
		"sky_top": Color(0.20, 0.20, 0.32), "sky_horizon": Color(0.86, 0.46, 0.30),
		"fog_color": Color(0.52, 0.38, 0.34), "fog_density": 0.0013,
		"exposure": 1.05, "lit_ratio": 0.35,
	},
	"night": {
		"sun_energy": 0.10, "sun_color": Color(0.40, 0.48, 0.72), "sun_angle": 34.0,
		"ambient_energy": 0.26, "ambient_color": Color(0.13, 0.15, 0.22),
		"sky_top": Color(0.02, 0.03, 0.07), "sky_horizon": Color(0.07, 0.08, 0.13),
		"fog_color": Color(0.05, 0.06, 0.10), "fog_density": 0.0018,
		"exposure": 1.45, "lit_ratio": 0.62,
	},
}

const ORDER := ["predawn", "dawn", "day", "dusk", "night"]


## Pick the period for a given clock hour, so the world state's time drives the lighting.
static func period_for_hour(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	if h < 5.5:
		return "night"
	if h < 6.8:
		return "predawn"
	if h < 8.5:
		return "dawn"
	if h < 16.5:
		return "day"
	if h < 18.8:
		return "dusk"
	return "night"


static func preset(period: String) -> Dictionary:
	return PERIODS.get(period, PERIODS["day"])


## Apply a period to an already-built environment. Everything a period controls has to be
## updated here — an earlier version changed only the sun and the fog, and the sky stayed
## daylight-blue at midnight while the street went black.
static func apply(state: Dictionary, period: String) -> void:
	var p := preset(period)
	var env: Environment = state["env"]
	env.ambient_light_energy = p["ambient_energy"]
	env.ambient_light_color = p["ambient_color"]
	env.tonemap_exposure = p["exposure"]
	env.fog_light_color = p["fog_color"]
	env.fog_density = p["fog_density"]
	env.glow_enabled = period == "night" or period == "predawn" or period == "dusk"
	var sky := env.sky
	if sky != null and sky.sky_material is ProceduralSkyMaterial:
		var sm: ProceduralSkyMaterial = sky.sky_material
		sm.sky_top_color = p["sky_top"]
		sm.sky_horizon_color = p["sky_horizon"]
		sm.ground_horizon_color = p["sky_horizon"].darkened(0.35)
		sm.ground_bottom_color = p["sky_top"].darkened(0.6)
	var sun: DirectionalLight3D = state["sun"]
	sun.light_energy = p["sun_energy"]
	sun.light_color = p["sun_color"]
	sun.rotation_degrees = Vector3(-float(p["sun_angle"]), 128.0, 0.0)
	state["period"] = period
	state["lit_ratio"] = p["lit_ratio"]


## Build the environment and key light for a period. Returns both so the caller can keep
## references and update them as time passes instead of rebuilding the scene.
static func build(parent: Node3D, period: String) -> Dictionary:
	var p := preset(period)

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	# A previous rig may still be leaving the tree this frame; a unique name keeps the lookup
	# unambiguous instead of silently returning the rig that is being freed.
	we.name += "_" + str(Time.get_ticks_usec() % 100000)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = p["sky_top"]
	sm.sky_horizon_color = p["sky_horizon"]
	sm.ground_horizon_color = p["sky_horizon"].darkened(0.35)
	sm.ground_bottom_color = p["sky_top"].darkened(0.6)
	sm.sun_angle_max = 26.0
	sm.sun_curve = 0.12
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = p["ambient_energy"]
	env.ambient_light_color = p["ambient_color"]
	env.ambient_light_sky_contribution = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = p["exposure"]
	env.tonemap_white = 1.0
	env.fog_enabled = true
	env.fog_light_color = p["fog_color"]
	env.fog_density = p["fog_density"]
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.4
	env.fog_sun_scatter = 0.15
	# Wet ground and humid air make a little glow believable; the Compatibility renderer
	# supports glow, and it is the cheapest way to make lamps read at night.
	env.glow_enabled = period == "night" or period == "predawn" or period == "dusk"
	env.glow_intensity = 0.55
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-float(p["sun_angle"]), 128.0, 0.0)
	sun.light_energy = p["sun_energy"]
	sun.light_color = p["sun_color"]
	sun.light_specular = 0.30
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.6
	parent.add_child(sun)

	return {"env": env, "sun": sun, "we": we, "period": period, "lit_ratio": p["lit_ratio"]}
