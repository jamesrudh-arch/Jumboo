# District night captures — visual review, PARTIAL

These six images are actual Godot mission-scene captures, produced by
`tools/pipeline/capture_districts.sh /tmp/district_captures_retry` using
`4.7.stable.custom_build` at branch state `9ec722b`. They were preserved from the successful
retry, not re-rendered with 4.7.2. The numerical `district_light_gate.py` passed all six then;
that only measures brightness percentiles, not visual quality or gameplay. Each image is one
fixed viewpoint at night: none proves daytime presentation, movement, the whole district, or
mobile performance.

| District | Visual observation | SHA-256 |
|---|---|---|
| Ashfield | Repeated low-poly trees and lamp posts; vacant straight street, little activity. | `9bf43e248d0d32b553dd51e3d1eb4249a2b9e0e044978596d18d636dc6e7da2c` |
| Harbor | Uniform facades and empty road; scene reads repetitive and uninhabited. | `3433119c3fd1a1499c1f99e47634abc1e8ab01fb8a06491546bbac1f20f337b3` |
| Neon | Pink light panels provide distinction, but the street is empty, dark and repetitive. | `acd7c87433fffbd65b0d5f0e656ef87651980791f03404fd5883b2fd255fa2dc` |
| Hollows | A narrow foreground object cuts vertically across Marcus; camera/geometry obstruction needs investigation. Repeated facade and empty street. | `b78d69daafd294b7c845d09e7ecd85365475de07d6327aab31d955f11967a83d` |
| Foundry | Industrial facade is recognisable, but street is vacant with sparse repeated props and hard shadows. | `87f0d9742ed79a10c083a986715ab360407806b03afa852c76ec404026929728` |
| Crown | Glass grid distinguishes the area, but the view is vacant with sparse ground-level detail and hard shadows. | `d2bdbf97eb65118b02ffc6588b72339fa292a2346fa58d2cdc60305d97660c45` |

All six require visual and experiential improvement, not merely another pixel threshold. These
observations are limited to the preserved frames; they do not establish that pedestrians or vehicles
are absent elsewhere. District visual acceptance is **FAIL**, and day/night full-district, animation,
video and device review remain **UNVERIFIED**. The image paths are under `evidence/districts_night/`.
