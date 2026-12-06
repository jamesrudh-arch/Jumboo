# Research

The analysis the game is built from, kept next to the code because a design decision
without its reasoning is a decision nobody can revisit.

- **[live-city.md](live-city.md)** — how GTA V, Cyberpunk 2077 and Red Dead Redemption 2
  make a city feel inhabited, why each approach works, where each one fails in ways
  players have documented for a decade, and the resulting specification for LEVERAGE:
  population targets, spawn-ring rules, and seven upgrades the reference games do not
  have.
- **[assets.md](assets.md)** — what is in `assets/`, where every file came from, what the
  download environment actually allowed, and the honest account of the three gaps that
  remain: crowd variety, trains, and engine ambience.

## The one-paragraph version

Every game in this genre fakes its crowd, and the ones that feel most alive hide it best
— GTA V shows twenty-five pedestrians on a busy pavement and they never arrive on screen.
Cyberpunk shows hundreds and feels thinner, because density without intent reads as a
puppet show. Red Dead Redemption 2 shows few animals and feels fullest of all, because
every one of them has a place and a time. So LEVERAGE targets **~24 people within 45 m,
spawned out of view beyond 40 m, validated on arrival, and given a reason to be there** —
and spends the money it does not spend on bodies on props, on surfaces, and on sound that
comes from a position in the world.
