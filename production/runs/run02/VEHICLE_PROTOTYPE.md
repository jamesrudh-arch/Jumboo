# Vehicle prototype — physics and interaction only

**This is not the R1.6 vehicle pilot and must never be reported as one passing.**

The owner directed (2026-11-27) that a free CC0 car may be used as an explicitly-labelled prototype rather
than leaving the vehicle work fully blocked. R1.6 classifies low-poly starter packs as STUDY ONLY and the
vehicle pilot requires a cabin with glass, seats, belts, steering wheel, pedals, dashboard, gauges and
mirrors. That asset still does not exist in this project.

## Asset provenance

| Field | Value |
|---|---|
| File | `assets_source/cc0/vuena_toy_cars/muscle_blue.glb` → `game/assets/vehicles/proto_car.glb` |
| Creator | Vuena |
| Source | `https://github.com/Vuena/free-low-poly-toy-cars-cc0` (GLB/02_muscle) |
| Retrieved | 2026-11-27 |
| Licence | **CC0-1.0**, full text committed beside the asset as `CC0_LICENSE.txt` |
| SHA-256 | `a27f8e4db5428e74486611ce04e859dfd3579b7d88ad15d33d7e0e3107e12a7a` |
| Geometry | 8,734 vertices / 6,664 triangles, 2 embedded images, extent 1.91 × 1.79 × 3.64 m |
| Validator | `GLBVAL errors=0 warnings=0` |
| Attribution | Not required (CC0) |
| Restrictions | Creator states the models are procedurally built with AI-assisted tooling and are generic toys with no real vehicle marques or logos |

Full provenance record: `assets_source/cc0/vuena_toy_cars/PROVENANCE.json`.

## What `scripts/vehicle_proto.gd` actually implements

Class-specific driving behaviour rather than a generic "move the body forward" script:

* steering that falls off with speed, so the car is not twitchy at speed but still turns in a yard
* brake/reverse share one input, with reverse only engaging once nearly stopped
* handbrake
* a driver gate: **the car does not drive with nobody aboard**
* entry and exit

## Measured results (`game/tests/vehicle_proto_check.gd`)

```
CAR load_err=0
CAR model_mesh_instances=5
CAR settle_y=0.608 grounded=4/4
CAR PASS wheels_contact_ground grounded=4/4
CAR PASS chassis_not_sunk y=0.61
CAR PASS no_motion_without_driver horizontal_moved=0.00 m
CAR entered driver=CarBody
CAR travelled=3.23 top=5.93 m/s
CAR PASS accelerates travelled=3.23 m
CAR PASS reaches_speed top=5.93 m/s
CAR steer_delta=0.447 rad
CAR PASS steering_turns_car delta=0.447 rad
CAR after_brake speed=1.38 (top 5.93)
CAR PASS brakes_slows_car speed=1.38 vs top=5.93
CAR exited driver=CarBody
CAR after_exit speed=0.55
CAR PASS stops_after_exit speed=0.55
CAR RESULT PASS fails=0
```

Visual: `production/runs/run02/evidence/rebuild/vehicle_proto.png` — the car under power on the Ashfield
carriageway with the rebuilt terraces and street lamps behind it.

## Defects this test found (both were real)

1. **An abandoned car coasted forever.** `exit()` set `brake` once, and `_physics_process` wrote it back to
   `0.0` on the very next frame, so the vehicle rolled on indefinitely — measured still moving at 2.96 m/s
   seconds after the driver stepped out. The no-driver state is now re-asserted every frame.
2. **The first fix froze the car in mid-air.** Zeroing `linear_velocity` while the chassis was still
   dropping onto its springs left it suspended, reported as `grounded=0/4 settle_y=1.235`. Vertical motion
   is now preserved and the car is only arrested once a wheel is actually in contact.

Two further failures were **faults in the test, not the game**, and are recorded because the distinction
matters: pressing the throttle with no driver aboard (correctly refused, but I had not called `enter()`), and
measuring `distance_to()` from the spawn point while the chassis was still falling, which counted 0.71 m of
vertical drop as "the car drove itself".

## Flakiness, diagnosed and fixed

The vehicle check initially passed standalone and failed inside the batch gate, between `0.38` and `0.71`
m/s on `stops_after_exit`. Rather than loosen the threshold, the stopping curve was instrumented and the
cause found to be two separate real problems:

1. **Braking was physically far too weak.** `brake = 28.0` per wheel is 112 N against 1,200 kg — measured
   deceleration was 4.0 → 1.7 m/s in one second, about 2.2 m/s², which is bicycle-grade. Raised to 2,000
   per wheel (~6.7 m/s², a realistic hard stop).
2. **The test scheduled itself in frames, not seconds.** Headless `SceneTree` frames are not 1/60 s; they
   run as fast as the machine allows, so a frame-based schedule simulated a *different* amount of driving on
   every run (travelled 2.98–3.33 m, exit speed 0.38–0.71 m/s). The harness now gates on elapsed simulated
   time, which is the only correct basis for asserting on vehicle physics.

A parked car is now also an explicit state: once an abandoned vehicle has slowed below 0.9 m/s with a wheel
resting, its horizontal velocity is held at zero rather than left to decay through the raycast friction
model, which kept feeding back a residual and was the direct cause of the `0.4–0.7 m/s` plateau.

Result: **6/6 consecutive runs PASS** after the fix.

## What is still missing for the pilot

Cockpit and interior, tyres with sidewalls and tread, rims, brakes, suspension articulation beyond the
raycast springs, weight transfer, damage, lights, wipers, mirrors, sound, AI traffic interaction and
physical-device performance. **Vehicle pilot status: UNVERIFIED.** Production candidate remains VEH-04,
which needs owner purchase approval.
