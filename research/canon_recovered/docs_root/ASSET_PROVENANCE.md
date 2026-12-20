# Asset provenance

Every model shipped in `game/assets/models/` is listed here with its source, licence and
author, because `AGENTS.md` requires recorded provenance for any third-party asset and a
model without a licence does not ship. The same data is written beside each mesh in its
`.json`, which is what the game itself reads.

Conversion: `tools/assetkit/glb2tres.py` (see `tools/assetkit/README.md`). Nothing is
decimated, retopologised or substituted: every primitive and every material in the source
file is reproduced.

## Licences in use

| Licence | What it permits |
|---|---|
| CC0 1.0 Universal | Public domain dedication. Commercial use, modification, redistribution, no attribution required. Attribution given anyway. |

## Sources

| Pack | Repository | Licence | Author |
|---|---|---|---|
| Kenney 3D kits | https://github.com/shorepine/kenney | CC0 1.0 | Kenney (kenney.nl) |
| Kit Cidade Lowpoly | https://github.com/kayquer/kit-cidade-lowpoly | CC0 1.0 | kayquer |

## Every model

| Name | Author | Licence | Triangles | Size (m) | Source |
|---|---|---|---|---|---|
| `bldg_com_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 1252 | 0.88 x 1.29 x 0.94 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-a.glb |
| `bldg_com_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 1276 | 0.97 x 1.29 x 0.94 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-b.glb |
| `bldg_com_c` | Kenney (kenney.nl) | CC0 1.0 Universal | 1195 | 0.88 x 0.89 x 1.09 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-c.glb |
| `bldg_com_d` | Kenney (kenney.nl) | CC0 1.0 Universal | 1100 | 0.84 x 1.29 x 0.90 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-d.glb |
| `bldg_com_e` | Kenney (kenney.nl) | CC0 1.0 Universal | 1509 | 1.64 x 0.89 x 1.01 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-e.glb |
| `bldg_com_f` | Kenney (kenney.nl) | CC0 1.0 Universal | 1794 | 0.84 x 1.69 x 1.03 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-f.glb |
| `bldg_com_g` | Kenney (kenney.nl) | CC0 1.0 Universal | 2006 | 0.97 x 1.69 x 0.92 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-g.glb |
| `bldg_com_h` | Kenney (kenney.nl) | CC0 1.0 Universal | 1512 | 0.88 x 1.29 x 1.01 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-h.glb |
| `bldg_ind_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 2046 | 2.08 x 1.47 x 1.24 | https://github.com/shorepine/kenney/blob/main/3d/city-industrial/building-a.glb |
| `bldg_ind_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 2422 | 2.08 x 1.47 x 1.26 | https://github.com/shorepine/kenney/blob/main/3d/city-industrial/building-b.glb |
| `bldg_ind_c` | Kenney (kenney.nl) | CC0 1.0 Universal | 1780 | 1.88 x 1.25 x 2.11 | https://github.com/shorepine/kenney/blob/main/3d/city-industrial/building-c.glb |
| `bldg_tower_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 1292 | 1.36 x 2.88 x 1.36 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-skyscraper-a.glb |
| `bldg_tower_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 1592 | 1.36 x 4.48 x 1.36 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/building-skyscraper-b.glb |
| `car_ambulance` | Kenney (kenney.nl) | CC0 1.0 Universal | 2804 | 1.50 x 1.80 x 3.25 | https://github.com/shorepine/kenney/blob/main/3d/car/ambulance.glb |
| `car_firetruck` | Kenney (kenney.nl) | CC0 1.0 Universal | 2767 | 1.50 x 1.70 x 3.40 | https://github.com/shorepine/kenney/blob/main/3d/car/firetruck.glb |
| `car_hatch_sports` | Kenney (kenney.nl) | CC0 1.0 Universal | 2088 | 1.30 x 1.10 x 2.85 | https://github.com/shorepine/kenney/blob/main/3d/car/hatchback-sports.glb |
| `car_police` | Kenney (kenney.nl) | CC0 1.0 Universal | 2304 | 1.50 x 1.30 x 3.10 | https://github.com/shorepine/kenney/blob/main/3d/car/police.glb |
| `car_race` | Kenney (kenney.nl) | CC0 1.0 Universal | 1952 | 1.30 x 0.73 x 2.56 | https://github.com/shorepine/kenney/blob/main/3d/car/race.glb |
| `car_sedan` | Kenney (kenney.nl) | CC0 1.0 Universal | 2032 | 1.50 x 1.30 x 2.55 | https://github.com/shorepine/kenney/blob/main/3d/car/sedan.glb |
| `car_sedan_real` | Kenney | CC0 1.0 | 2032 | 1.50 x 1.30 x 2.55 |  |
| `car_sedan_sports` | Kenney (kenney.nl) | CC0 1.0 Universal | 2088 | 1.30 x 1.10 x 2.55 | https://github.com/shorepine/kenney/blob/main/3d/car/sedan-sports.glb |
| `car_suv` | Kenney (kenney.nl) | CC0 1.0 Universal | 2474 | 1.50 x 1.30 x 2.70 | https://github.com/shorepine/kenney/blob/main/3d/car/suv.glb |
| `car_suv_luxury` | Kenney (kenney.nl) | CC0 1.0 Universal | 2086 | 1.50 x 1.30 x 2.85 | https://github.com/shorepine/kenney/blob/main/3d/car/suv-luxury.glb |
| `car_taxi` | Kenney (kenney.nl) | CC0 1.0 Universal | 2072 | 1.50 x 1.50 x 2.75 | https://github.com/shorepine/kenney/blob/main/3d/car/taxi.glb |
| `car_van` | Kenney (kenney.nl) | CC0 1.0 Universal | 2082 | 1.50 x 1.35 x 2.75 | https://github.com/shorepine/kenney/blob/main/3d/car/van.glb |
| `chimney_large` | Kenney (kenney.nl) | CC0 1.0 Universal | 212 | 1.00 x 1.70 x 1.00 | https://github.com/shorepine/kenney/blob/main/3d/city-industrial/chimney-large.glb |
| `cidade_ambulance` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 624 | 0.52 x 0.61 x 1.12 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/ambulancia.glb |
| `cidade_apartments` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1208 | 1.90 x 2.84 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/residencial/predio_apartamentos.glb |
| `cidade_araucaria` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 548 | 1.37 x 1.80 x 1.36 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/vegetacao/araucaria.glb |
| `cidade_bank` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 662 | 1.91 x 1.36 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/comercial/banco.glb |
| `cidade_bench` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 420 | 0.72 x 0.37 x 0.22 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/banco_praca.glb |
| `cidade_bicycle` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 332 | 0.16 x 0.36 x 0.62 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/bicicleta.glb |
| `cidade_bin` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 284 | 0.22 x 0.50 x 0.26 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/lixeira.glb |
| `cidade_bridge` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 428 | 2.00 x 0.57 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/ruas/ponte.glb |
| `cidade_bus` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 616 | 0.56 x 0.66 x 1.82 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/onibus.glb |
| `cidade_bus_stop` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 480 | 1.13 x 0.84 x 0.51 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/ponto_onibus.glb |
| `cidade_canoe` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 296 | 1.50 x 0.15 x 1.50 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/beira_rio/canoa.glb |
| `cidade_capybara` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 300 | 0.61 x 0.30 x 0.64 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/beira_rio/capivara.glb |
| `cidade_carro` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 464 | 0.48 x 0.38 x 0.92 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/carro.glb |
| `cidade_clinic` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 724 | 2.00 x 1.16 x 2.01 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/posto_saude.glb |
| `cidade_corner_shop` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 652 | 1.92 x 1.24 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/comercial/loja_esquina.glb |
| `cidade_drinking_fountain` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 472 | 0.39 x 0.44 x 0.35 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/bebedouro.glb |
| `cidade_duplex` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 564 | 1.90 x 1.53 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/residencial/casa_sobrado.glb |
| `cidade_fishing_boat` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 412 | 1.70 x 0.59 x 1.70 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/beira_rio/barco_pesca.glb |
| `cidade_forest_tree` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 208 | 2.00 x 1.56 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/terreno/arvores_mata.glb |
| `cidade_grass` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 24 | 2.00 x 0.30 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/terreno/grama.glb |
| `cidade_heron` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 222 | 0.38 x 0.67 x 0.42 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/beira_rio/garca.glb |
| `cidade_hospital` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1224 | 4.00 x 2.64 x 4.08 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/hospital.glb |
| `cidade_hotel` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 678 | 1.90 x 3.35 x 1.98 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/comercial/hotel.glb |
| `cidade_house` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 584 | 1.90 x 1.15 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/residencial/casa_simples.glb |
| `cidade_hydrant` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 422 | 0.23 x 0.33 x 0.21 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/hidrante.glb |
| `cidade_ipe` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 388 | 1.10 x 1.73 x 0.76 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/vegetacao/ipe_amarelo.glb |
| `cidade_kiosk` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 462 | 0.92 x 1.03 x 1.06 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/quiosque.glb |
| `cidade_market` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 512 | 1.90 x 0.93 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/comercial/mercado.glb |
| `cidade_monument` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1154 | 4.00 x 3.14 x 4.05 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/monumento.glb |
| `cidade_palm` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 636 | 0.96 x 1.95 x 1.01 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/vegetacao/buriti.glb |
| `cidade_plant_pot` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 328 | 0.46 x 0.41 x 0.46 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/vaso_planta.glb |
| `cidade_playground` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 596 | 1.54 x 0.68 x 1.07 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/parquinho.glb |
| `cidade_plaza` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 496 | 2.00 x 1.27 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/ruas/praca.glb |
| `cidade_police` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 772 | 2.00 x 1.81 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/policia.glb |
| `cidade_power_pole` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 264 | 2.00 x 2.63 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/energia/poste_energia.glb |
| `cidade_recycling_bin` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 936 | 0.95 x 0.51 x 0.32 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/lixeira_seletiva.glb |
| `cidade_refuse` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 616 | 0.56 x 0.72 x 1.50 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/caminhao_lixo.glb |
| `cidade_reservoir` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 868 | 2.00 x 2.06 x 2.03 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/agua/reservatorio.glb |
| `cidade_restaurant` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 738 | 1.90 x 1.32 x 1.91 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/comercial/restaurante.glb |
| `cidade_rocks` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 108 | 0.70 x 0.30 x 0.48 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/vegetacao/pedras.glb |
| `cidade_school` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1328 | 4.06 x 1.65 x 4.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/escola.glb |
| `cidade_shrub` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 200 | 0.64 x 0.29 x 0.58 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/vegetacao/arbustos.glb |
| `cidade_signal` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 480 | 0.99 x 1.38 x 0.22 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/semaforo.glb |
| `cidade_signal_ped` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 212 | 0.14 x 0.88 x 0.18 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/semaforo_pedestre.glb |
| `cidade_stop_sign` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 136 | 0.28 x 0.82 x 0.10 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/placa_pare.glb |
| `cidade_street_light` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 236 | 0.63 x 1.72 x 0.19 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/poste_luz.glb |
| `cidade_taxi` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 520 | 0.48 x 0.43 x 0.97 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/taxi.glb |
| `cidade_terrace` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 588 | 1.90 x 0.99 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/residencial/casas_geminadas.glb |
| `cidade_tower` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1008 | 1.90 x 3.93 x 1.90 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/residencial/predio_alto.glb |
| `cidade_truck` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 676 | 0.56 x 0.63 x 1.43 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/veiculos/caminhao.glb |
| `cidade_university` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1352 | 6.00 x 3.39 x 6.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/universidade.glb |
| `cidade_warehouse` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 748 | 2.00 x 1.11 x 2.05 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/industrial/galpao.glb |
| `cidade_water_tank` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1232 | 2.00 x 2.80 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/agua/caixa_dagua.glb |
| `cidade_wood_fence` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 348 | 2.00 x 0.34 x 0.07 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/mobiliario/cerca_madeira.glb |
| `cidade_workshop` | kayquer (Kit Cidade Lowpoly) | CC0 1.0 Universal | 1164 | 2.00 x 1.13 x 2.00 | https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/industrial/oficina.glb |
| `detail_awning` | Kenney (kenney.nl) | CC0 1.0 Universal | 40 | 0.40 x 0.40 x 0.15 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/detail-awning.glb |
| `detail_awning_wide` | Kenney (kenney.nl) | CC0 1.0 Universal | 40 | 0.80 x 0.40 x 0.15 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/detail-awning-wide.glb |
| `detail_cables_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 4 | 1.00 x 0.14 x 0.00 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-cables-type-a.glb |
| `detail_cables_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 4 | 1.00 x 0.14 x 0.00 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-cables-type-b.glb |
| `detail_lamp` | Kenney (kenney.nl) | CC0 1.0 Universal | 68 | 0.09 x 0.96 x 0.26 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-light-single.glb |
| `detail_parasol_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 96 | 0.35 x 0.45 x 0.40 | https://github.com/shorepine/kenney/blob/main/3d/city-commercial/detail-parasol-a.glb |
| `detail_tank` | Kenney (kenney.nl) | CC0 1.0 Universal | 236 | 0.85 x 0.42 x 0.52 | https://github.com/shorepine/kenney/blob/main/3d/city-industrial/detail-tank.glb |
| `detail_traffic_light` | Kenney (kenney.nl) | CC0 1.0 Universal | 114 | 0.16 x 1.04 x 0.58 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-light-traffic.glb |
| `fence` | Kenney (kenney.nl) | CC0 1.0 Universal | 88 | 0.47 x 0.27 x 0.07 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/fence.glb |
| `food_apple` | Kenney (kenney.nl) | CC0 1.0 Universal | 136 | 0.20 x 0.19 x 0.20 | https://github.com/shorepine/kenney/blob/main/3d/food/apple.glb |
| `food_banana` | Kenney (kenney.nl) | CC0 1.0 Universal | 104 | 0.14 x 0.20 x 0.63 | https://github.com/shorepine/kenney/blob/main/3d/food/banana.glb |
| `food_bowl` | Kenney (kenney.nl) | CC0 1.0 Universal | 84 | 0.50 x 0.21 x 0.58 | https://github.com/shorepine/kenney/blob/main/3d/food/bowl.glb |
| `food_bread` | Kenney (kenney.nl) | CC0 1.0 Universal | 116 | 0.44 x 0.04 x 0.37 | https://github.com/shorepine/kenney/blob/main/3d/food/bread.glb |
| `food_oil` | Kenney (kenney.nl) | CC0 1.0 Universal | 96 | 0.14 x 0.62 x 0.14 | https://github.com/shorepine/kenney/blob/main/3d/food/bottle-oil.glb |
| `house_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 1174 | 1.30 x 0.83 x 1.03 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-a.glb |
| `house_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 1748 | 1.83 x 1.14 x 1.14 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-b.glb |
| `house_c` | Kenney (kenney.nl) | CC0 1.0 Universal | 1196 | 1.29 x 1.03 x 1.03 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-c.glb |
| `house_d` | Kenney (kenney.nl) | CC0 1.0 Universal | 1757 | 1.76 x 1.24 x 1.03 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-d.glb |
| `house_e` | Kenney (kenney.nl) | CC0 1.0 Universal | 1731 | 1.30 x 1.14 x 1.03 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-e.glb |
| `house_f` | Kenney (kenney.nl) | CC0 1.0 Universal | 1616 | 1.43 x 1.14 x 1.41 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-f.glb |
| `house_g` | Kenney (kenney.nl) | CC0 1.0 Universal | 1067 | 1.45 x 0.77 x 1.18 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-g.glb |
| `house_h` | Kenney (kenney.nl) | CC0 1.0 Universal | 770 | 1.30 x 0.74 x 0.92 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/building-type-h.glb |
| `light_curved` | Kenney (kenney.nl) | CC0 1.0 Universal | 92 | 0.05 x 0.68 x 0.23 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/light-curved.glb |
| `light_double` | Kenney (kenney.nl) | CC0 1.0 Universal | 152 | 0.05 x 0.68 x 0.40 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/light-curved-double.glb |
| `light_square` | Kenney (kenney.nl) | CC0 1.0 Universal | 60 | 0.05 x 0.60 x 0.24 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/light-square.glb |
| `light_square_cross` | Kenney (kenney.nl) | CC0 1.0 Universal | 134 | 0.42 x 0.60 x 0.42 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/light-square-cross.glb |
| `market_basket` | Kenney (kenney.nl) | CC0 1.0 Universal | 288 | 0.35 x 0.25 x 0.35 | https://github.com/shorepine/kenney/blob/main/3d/mini-market/shopping-basket.glb |
| `market_bread` | Kenney (kenney.nl) | CC0 1.0 Universal | 362 | 0.70 x 0.50 x 0.60 | https://github.com/shorepine/kenney/blob/main/3d/mini-market/display-bread.glb |
| `market_freezer` | Kenney (kenney.nl) | CC0 1.0 Universal | 180 | 0.80 x 0.35 x 0.60 | https://github.com/shorepine/kenney/blob/main/3d/mini-market/freezer.glb |
| `market_fruit` | Kenney (kenney.nl) | CC0 1.0 Universal | 650 | 0.60 x 0.52 x 0.60 | https://github.com/shorepine/kenney/blob/main/3d/mini-market/display-fruit.glb |
| `market_shelf_bags` | Kenney (kenney.nl) | CC0 1.0 Universal | 892 | 0.80 x 0.86 x 0.70 | https://github.com/shorepine/kenney/blob/main/3d/mini-market/shelf-bags.glb |
| `market_shelf_boxes` | Kenney (kenney.nl) | CC0 1.0 Universal | 436 | 0.80 x 0.85 x 0.70 | https://github.com/shorepine/kenney/blob/main/3d/mini-market/shelf-boxes.glb |
| `person_female_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 876 | 1.10 x 0.78 x 0.50 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-female-a.glb |
| `person_female_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 742 | 0.77 x 0.72 x 0.42 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-female-b.glb |
| `person_female_c` | Kenney (kenney.nl) | CC0 1.0 Universal | 732 | 0.77 x 0.78 x 0.50 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-female-c.glb |
| `person_female_d` | Kenney (kenney.nl) | CC0 1.0 Universal | 797 | 0.77 x 0.78 x 0.50 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-female-d.glb |
| `person_male_a` | Kenney (kenney.nl) | CC0 1.0 Universal | 723 | 0.77 x 0.67 x 0.34 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-male-a.glb |
| `person_male_b` | Kenney (kenney.nl) | CC0 1.0 Universal | 690 | 0.77 x 0.66 x 0.39 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-male-b.glb |
| `person_male_c` | Kenney (kenney.nl) | CC0 1.0 Universal | 793 | 0.77 x 0.79 x 0.46 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-male-c.glb |
| `person_male_d` | Kenney (kenney.nl) | CC0 1.0 Universal | 711 | 0.77 x 0.72 x 0.34 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-male-d.glb |
| `person_male_e` | Kenney (kenney.nl) | CC0 1.0 Universal | 710 | 0.77 x 0.68 x 0.34 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-male-e.glb |
| `person_male_f` | Kenney (kenney.nl) | CC0 1.0 Universal | 701 | 0.77 x 0.67 x 0.34 | https://github.com/shorepine/kenney/blob/main/3d/mini-characters/character-male-f.glb |
| `probe_box` |  | CC BY 4.0 test | 12 | 1.00 x 1.00 x 1.00 |  |
| `prop_barrier` | Kenney (kenney.nl) | CC0 1.0 Universal | 60 | 0.10 x 0.12 x 0.23 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/construction-barrier.glb |
| `prop_bench` | Kenney (kenney.nl) | CC0 1.0 Universal | 84 | 0.60 x 0.41 x 0.32 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-bench.glb |
| `prop_cone` | Kenney (kenney.nl) | CC0 1.0 Universal | 66 | 0.07 x 0.09 x 0.07 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/construction-cone.glb |
| `prop_dumpster` | Kenney (kenney.nl) | CC0 1.0 Universal | 22 | 0.60 x 0.54 x 0.45 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-dumpster-closed.glb |
| `prop_dumpster_open` | Kenney (kenney.nl) | CC0 1.0 Universal | 24 | 0.60 x 0.55 x 0.48 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/detail-dumpster-open.glb |
| `prop_pallet` | Kenney (kenney.nl) | CC0 1.0 Universal | 84 | 1.00 x 0.15 x 1.00 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/pallet.glb |
| `prop_planks` | Kenney (kenney.nl) | CC0 1.0 Universal | 36 | 1.13 x 0.10 x 0.57 | https://github.com/shorepine/kenney/blob/main/3d/retro-urban/planks.glb |
| `prop_planter` | Kenney (kenney.nl) | CC0 1.0 Universal | 204 | 0.40 x 0.18 x 0.30 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/planter.glb |
| `prop_site_light` | Kenney (kenney.nl) | CC0 1.0 Universal | 100 | 0.07 x 0.23 x 0.07 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/construction-light.glb |
| `road_crossing` | Kenney (kenney.nl) | CC0 1.0 Universal | 104 | 1.00 x 0.02 x 1.00 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/road-crossing.glb |
| `road_roundabout` | Kenney (kenney.nl) | CC0 1.0 Universal | 1636 | 3.00 x 0.02 x 3.00 | https://github.com/shorepine/kenney/blob/main/3d/city-roads/road-roundabout.glb |
| `tractor` | Kenney (kenney.nl) | CC0 1.0 Universal | 2044 | 1.34 x 1.60 x 2.20 | https://github.com/shorepine/kenney/blob/main/3d/car/tractor.glb |
| `tree_large` | Kenney (kenney.nl) | CC0 1.0 Universal | 42 | 0.21 x 0.77 x 0.24 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/tree-large.glb |
| `tree_small` | Kenney (kenney.nl) | CC0 1.0 Universal | 42 | 0.21 x 0.57 x 0.24 | https://github.com/shorepine/kenney/blob/main/3d/city-suburban/tree-small.glb |
| `truck_box` | Kenney (kenney.nl) | CC0 1.0 Universal | 2082 | 1.50 x 1.30 x 2.95 | https://github.com/shorepine/kenney/blob/main/3d/car/truck.glb |
| `truck_delivery` | Kenney (kenney.nl) | CC0 1.0 Universal | 2476 | 1.50 x 1.65 x 3.25 | https://github.com/shorepine/kenney/blob/main/3d/car/delivery.glb |
| `truck_delivery_flat` | Kenney (kenney.nl) | CC0 1.0 Universal | 2574 | 1.50 x 1.35 x 3.25 | https://github.com/shorepine/kenney/blob/main/3d/car/delivery-flat.glb |
| `truck_flatbed` | Kenney (kenney.nl) | CC0 1.0 Universal | 2488 | 1.50 x 1.30 x 2.75 | https://github.com/shorepine/kenney/blob/main/3d/car/truck-flat.glb |
| `truck_garbage` | Kenney (kenney.nl) | CC0 1.0 Universal | 3124 | 1.60 x 1.60 x 3.45 | https://github.com/shorepine/kenney/blob/main/3d/car/garbage-truck.glb |
| `wheel_dark` | Kenney (kenney.nl) | CC0 1.0 Universal | 332 | 0.40 x 0.60 x 0.60 | https://github.com/shorepine/kenney/blob/main/3d/car/wheel-dark.glb |
| `wheel_default` | Kenney (kenney.nl) | CC0 1.0 Universal | 332 | 0.40 x 0.60 x 0.60 | https://github.com/shorepine/kenney/blob/main/3d/car/wheel-default.glb |

## Models not used, and why

- **Polyfork** (3,850 GLB models). `polyfork.dev` is not reachable from this environment
- HTTP 000. The index repository holds no model files, so nothing could be downloaded. The
- pack remains a valid source for a machine with network access to that host.
