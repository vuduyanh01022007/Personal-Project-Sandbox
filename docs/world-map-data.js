/*
 * Saltpine Cove - World Build Map data
 * ----------------------------------------------------------------------------
 * Canonical, human-editable map data consumed by docs/world-map.html and
 * docs/world-map.svg. Coordinates are Roblox studs on the XZ plane.
 *
 * Orientation: top-down. +X is east (right) and −X is west (left);
 * +Z is toward the forest/south side of the map and −Z is toward the
 * ocean/north sky. The coast opens at the top (−Z); Heartwood Forest and
 * the land border ridge sit at the bottom (+Z).
 *
 * Status values: "live" (implemented and verified; e05826f + expansion pass),
 * "wip" (implemented but waiting on the manual Studio visual pass), "planned"
 * (not yet built).
 *
 * Layers: districts, water, routes, mountains, forest, travel, poi, forage,
 * expansion, planning. Markers pick one layer; exclusions are drawn when
 * the planning layer is enabled; ocean barrier lines draw with expansion.
 */
window.WORLD_MAP_DATA = {
  meta: {
    title: "Saltpine Cove",
    subtitle: "World Build Map",
    kicker: "Cozy seaside homestead · world tracker",
    version: "Expansion pass · code complete · Studio pass pending",
    updated: "2026-12-16",
    headline: "Where everything sits, what is live, and what still needs a Studio eyeball.",
    sourceNote:
      "Top-down, in Roblox studs. +X → east, −X ← west, +Z ↓ toward the forest, −Z ↑ out to sea. The coast opens at the top (−Z); Heartwood Forest and the land border ridge sit at the bottom (+Z).",
    extent: 680,
    baseplate: 1400,
    coastShoreZ: -95,
    waterEdgeZ: -163,
    bounds: { minX: -720, maxX: 720, minZ: -720, maxZ: 720 },
    defaultCenter: [40, 0],
    defaultZoom: 1
  },

  statusColors: {
    live: { label: "In code", color: "#4f8a5b", soft: "#e4f1e5" },
    wip: { label: "Studio check", color: "#c07a36", soft: "#f9ecd9" },
    planned: { label: "Planned", color: "#6f83a6", soft: "#e8edf6" }
  },

  layers: [
    { id: "districts", label: "Districts & lots", hint: "Flat gameplay districts, lots, orchards, and market plaza", color: "#b58b4b", default: true },
    { id: "water", label: "Beach, pier & shoreline", hint: "Sand, fishing pier, and shoreline details", color: "#4a9ab0", default: true },
    { id: "routes", label: "Trails & lanes", hint: "Avenues, lanes, mountain paths, and the grove footpath", color: "#c9a66b", default: true },
    { id: "mountains", label: "Mountains & ridges", hint: "Interior peaks plus the border mountain ring (land sides only)", color: "#7d7b73", default: true },
    { id: "forest", label: "Forest cover", hint: "Dense mixed forest, the Heartwood Grove clearing, and the forest arrival clearing", color: "#4f7d5b", default: true },
    { id: "travel", label: "Travel landings", hint: "Fast-travel destinations and arrival yaw", color: "#c1903e", default: true },
    { id: "poi", label: "Landmarks & shops", hint: "Stalls, signs, ferryman berth, pier, and cascade pond", color: "#8b5e3c", default: true },
    { id: "expansion", label: "Expansion overlay", hint: "Grove, bike, ocean barriers, and new feature markers", color: "#b7683f", default: true },
    { id: "forage", label: "Forage nodes", hint: "Mountain and coast forage spawn points", color: "#7a9a62", default: false },
    { id: "planning", label: "Terrain exclusions", hint: "Flat-ground exclusion rectangles from WorldLayout.getExclusions()", color: "#8f7bb3", default: false }
  ],

  areas: [
    /* ------------------------------------------------------------------ *
     * Districts (flat gameplay zones)
     * ------------------------------------------------------------------ */
    {
      id: "farm",
      name: "Saltpine Farm",
      layer: "districts",
      kind: "district",
      shape: "rect",
      rect: { minX: -55, maxX: 55, minZ: -55, maxZ: 55 },
      status: "live",
      fill: "#f3e5bf",
      stroke: "#b58b4b",
      label: { text: "SALT PINE FARM", sub: "Spawn · 6 starter beds · 55×55 flat zone", size: "lg" },
      summary: "The shared farm, spawn landing, and starting plots at (0, 0).",
      details: [
        "Farm center (0, 0); flat exclusion and working yard span x/z −55..55.",
        "Spawn landing at (0, 0) with six starter beds around it: (−12,−12), (12,−12), (−12,0), (12,0), (−12,12), (12,12).",
        "Farm paths cross at spawn; farm sign at (21.4, 7.4) faces the yard.",
        "Avenue leaves north at (0, 24) toward Market Plaza; east lane leaves at (24, 0) toward the homesteads."
      ]
    },
    {
      id: "market-plaza",
      name: "Saltpine Market Plaza",
      layer: "districts",
      kind: "plaza",
      shape: "rect",
      rect: { minX: -48, maxX: 48, minZ: 157, maxZ: 203 },
      status: "live",
      fill: "#f4d9a4",
      stroke: "#bd8a3a",
      label: { text: "SALT PINE MARKET", sub: "Seed Shop · Selling Stand · Carpentry", size: "md", x: 0, z: 199 },
      summary: "Raised sand plaza with the three market stalls along z = 180.",
      details: [
        "Plaza deck is 96 wide × 46 deep, centered at (0, 180); the flat exclusion is x −48..48, z 149..211.",
        "Stalls sit at x = −28 (Seed Shop), 0 (Selling Stand), and 28 (Carpentry), facing z = 180.",
        "Market gate sign and south entrance sit around (0, 147); the farm avenue joins here.",
        "Expansion: the Carpentry Stand keeps the BuyFurniture remote but now crafts furniture from coins + materials."
      ]
    },
    {
      id: "orchard",
      name: "Saltpine Orchard",
      layer: "districts",
      kind: "orchard",
      shape: "rect",
      rect: { minX: 80, maxX: 164, minZ: 34, maxZ: 110 },
      status: "live",
      fill: "#dbe6b2",
      stroke: "#7e9759",
      label: { text: "SALTPINE ORCHARD", sub: "Cherry · birch · wide shade trees", size: "sm" },
      summary: "A 4×3 working orchard east of the farm with benches along z = 104.",
      details: [
        "Tree grid at x = 88, 110, 132, 154 and z = 44, 64, 84 (cherry, wide, birch, cherry).",
        "Benches at (100, 104) and (120, 104); orchard lamps at (80, 36), (121, 36), (110, 100)."
      ]
    },
    {
      id: "shelter-district",
      name: "Homestead Neighbourhood",
      layer: "districts",
      kind: "district",
      shape: "rect",
      rect: { minX: 160, maxX: 624, minZ: -232, maxZ: 374 },
      status: "live",
      fill: "#e6ecd5",
      stroke: "#8b9a72",
      label: { text: "HOMESTEAD LOTS", sub: "3 columns × 4 rows · 12 flat lots · yard + house build area", size: "md", x: 392, z: -218 },
      summary: "The flat garden neighbourhood east of the farm, with 12 homestead lots in a 3×4 grid.",
      details: [
        "Lot centers are 142 studs apart: x = 250, 392, 534; z = −142, 0, 142, 284.",
        "Each player is allocated a lane 0..11; first arrival starts at lane 0 (250, 0) on the lane out from the farm.",
        "Yard building uses the GridMath 3-stud lattice on each lot's pad (16×16 tent, 24×24 cabin, 28×28 cottage cells).",
        "Expansion: the buildable region expands into the house. Interior cells sit on the same lattice, relative to pad origin, at y = InteriorFloorY; yard and interior regions are disjoint, so cells must lie wholly in one region."
      ]
    },
    ...makeLots(),
    {
      id: "zone-cliffside",
      name: "Cliffside Terrace",
      layer: "districts",
      kind: "land-zone",
      shape: "rect",
      rect: { minX: 28, maxX: 76, minZ: -100, maxZ: -56 },
      status: "live",
      fill: "#efe5cf",
      stroke: "#9a8962",
      label: { text: "CLIFFSIDE TERRACE", sub: "6 plots · 300 coins + 4 Driftwood", size: "sm", x: 52, z: -96 },
      summary: "Unlockable 6-plot terrace above the cove, centered at (52, −78).",
      details: [
        "Unlock: 300 coins + 4 Driftwood (LandConfig, zone_cliffside_farm).",
        "6 plots in 3 columns, spacing 12×10, center (52, 6.1, −78); flat exclusion x 28..76, z −100..−56.",
        "Deed sign at (52, −58), facing yaw 180 on the approach."
      ]
    },
    {
      id: "zone-coastal",
      name: "Coastal Orchard",
      layer: "districts",
      kind: "land-zone",
      shape: "rect",
      rect: { minX: -84, maxX: -28, minZ: -108, maxZ: -64 },
      status: "live",
      fill: "#efe5cf",
      stroke: "#9a8962",
      label: { text: "COASTAL ORCHARD", sub: "8 plots · 650 coins + 3 Moon Shell · +15% growth", size: "sm", x: -56, z: -104 },
      summary: "Unlockable 8-plot salt-air orchard beside the shore, centered at (−56, −86).",
      details: [
        "Unlock: 650 coins + 3 Moon Shell (LandConfig, zone_coastal_farm).",
        "8 plots in 4 columns, spacing 11×10, center (−56, 1.8, −86); flat exclusion x −84..−28, z −108..−64.",
        "Coastal crops grow 15% faster here. Deed sign at (−56, −70), facing yaw 180."
      ]
    },
    {
      id: "mountain-district",
      name: "Mountain District",
      layer: "districts",
      kind: "district",
      shape: "rect",
      rect: { minX: -262, maxX: -30, minZ: -164, maxZ: 166 },
      status: "live",
      fill: "#cfd2bd",
      stroke: "#7a806c",
      label: { text: "MOUNTAIN DISTRICT", sub: "5 live + 6 new interior peaks · all below 81-stud Main Cliff", size: "sm", x: -146, z: 157 },
      summary: "The flat-basin mountain playground with the 81-stud Main Cliff, ten satellite peaks, stairs, and trails.",
      details: [
        "Flat exclusion x −262..−30, z −164..166 keeps terrain tiles out of the basin.",
        "Main Cliff at (−179, 20): 6 terraced tiers rising 81 studs, 124×96 base, climbable stairs on the east side.",
        "Five original interior climbs: North 46, South 33, East 27, South-East 15, and the 7-stud entrance foothill — all shorter than the border ring (95–130 studs).",
        "Six new shorter interior peaks fill open basin pockets: South-West Knoll (24), North-East Knoll (21), East Basin Peak (24), North-West Knoll (21), Beach-side Crag near (−81, −130) (18), and Central Basin Peak (22).",
        "All six new peaks sit clear of gravel trails, forage nodes, cliff stairs, the waterfall cascade, and Cascade Pond; Main Cliff stays the tallest interior mountain."
      ]
    },

    /* ------------------------------------------------------------------ *
     * Water / shoreline
     * ------------------------------------------------------------------ */
    {
      id: "beach",
      name: "Saltpine Beach",
      layer: "water",
      kind: "beach",
      shape: "polygon",
      points: [[-230, -130], [-150, -130], [-150, -95], [230, -95], [230, -163], [-230, -163]],
      status: "live",
      fill: "#f2dfb2",
      stroke: "#c8a56c",
      label: { text: "SALTPINE BEACH", sub: "Shells · driftwood · beach lanterns · wet sand at z −158.5", size: "md", x: 118, z: -112 },
      summary: "Sandy shore from x −230 to 230, opening onto the fishing pier at x 0.",
      details: [
        "Main beach x −150..230, z −163..−95; west sand extension x −230..−150, z −163..−130 wraps around the South Crag foothills.",
        "Wet sand band runs at z −162.5..−154.5; shore foam and animated breakers follow the waterline at z −163.",
        "Palm rows, shells, driftwood, beach mats, lanterns, and boulders line the sand away from the pier lane.",
        "Travel Coast lands at (0, −160) on the wet sand at the pier approach."
      ]
    },
    {
      id: "pier",
      name: "Fishing Pier",
      layer: "water",
      kind: "pier",
      shape: "rect",
      rect: { minX: -6, maxX: 6, minZ: -206, maxZ: -154 },
      status: "live",
      fill: "#b98a5a",
      stroke: "#76533a",
      label: { text: "FISHING PIER", sub: "12 wide × 52 long · lanterns · ferry berth at the end", size: "sm", x: 0, z: -172 },
      summary: "Wooden fishing pier centered at (0, −180), running from the beach out to z −206.",
      details: [
        "Deck is 12 wide × 52 long, centered at (0, −180), top about 1.1 studs above the shore.",
        "Pier rails at x ±6.1; lanterns run down the walkway; coast_5 forage node sits at (0, −185).",
        "Ferryman dock: boat at (13, −194), NPC at (3.2, −193), prompt radius 18; docked 300s, away 75s, initial delay 15s.",
        "Expansion: shoreline safety barrier at z ≈ −166 leaves a clear gap for x −6.4..6.4 at the pier."
      ]
    },

    /* ------------------------------------------------------------------ *
     * Forest cover (expansion)
     * ------------------------------------------------------------------ */
    {
      id: "gate-woods",
      name: "South Gate Woods",
      layer: "forest",
      kind: "forest",
      shape: "rect",
      rect: { minX: -275, maxX: 150, minZ: 222, maxZ: 388 },
      status: "live",
      pattern: "forest",
      fill: "#58825f",
      stroke: "none",
      summary: "Mixed woodland filling the open land between the market lane and Heartwood Forest.",
      details: [
        "ForestService scatters eligible land across the map (z ≥ −88) outside flat exclusions and clearing radii, so tree cover fills the gap here and wraps the homestead edges.",
        "Species mix: broadleaf, tall, wide, pine, birch, cherry, maple, dead, bush, and fern.",
        "Scale range spans small saplings to very large old-growth trees (about 0.8–2.6), with 13-stud minimum tree spacing and ~410 target trees forest-wide."
      ]
    },
    {
      id: "westwood-belt",
      name: "Westwood Belt",
      layer: "forest",
      kind: "forest",
      shape: "rect",
      rect: { minX: -565, maxX: -285, minZ: -88, maxZ: 392 },
      status: "live",
      pattern: "forest",
      fill: "#58825f",
      stroke: "none",
      label: { text: "WESTWOOD BELT", sub: "Foothill forest under the west ridge", size: "sm", x: -425, z: 250 },
      summary: "Dense woodland between the mountain district and the west border mountains.",
      details: [
        "Keeps the mountain exclusion basin clear; trees begin outside the −262..−30, −164..166 flat rectangle.",
        "Part of ForestService's ~410-tree mixed forest: 105 choppable timber trees and 60 wild material caches spawn across the land outside districts.",
        "Eligible land runs z ≥ −88, outside flat exclusions; trees snap to the tiled TerrainBuilder heightfield and sit near hills and foothills.",
        "Species mix: broadleaf, tall, wide, pine, birch, cherry, maple, dead, bush, and fern; scale 0.8–2.6."
      ]
    },
    {
      id: "heartwood-forest",
      name: "Heartwood Forest",
      layer: "forest",
      kind: "forest",
      shape: "rect",
      rect: { minX: -565, maxX: 610, minZ: 392, maxZ: 590 },
      status: "live",
      pattern: "forest",
      fill: "#4f7b5b",
      stroke: "none",
      label: { text: "HEARTWOOD FOREST", sub: "Mixed species · choppable timber · wild caches", size: "lg", x: -270, z: 572 },
      summary: "The southern land belt between the homesteads and the border ridge, home to the Heartwood Grove and Heartwood Forest travel landing.",
      details: [
        "Fast travel: Heartwood Forest destination at (0, 500), yaw 180, order 7, icon key \"pine\" (procedural pine pictogram).",
        "Arrival clearing has a 24-stud tree-free radius and a 20-stud visible clearing disc; forest scatter resumes around it.",
        "Wild-cache placement keeps a clear 6-stud corridor along the arrival-to-grove path.",
        "About 410 trees are targeted forest-wide (plus hand-placed arrival-ring and district-edge trees), including 105 choppable timber trees that respawn after 28–50 s.",
        "Starter choppable trees stand near the farm and market edges; dense choppable rings sit around the forest arrival."
      ]
    },
    {
      id: "forest-arrival-clearing",
      name: "Heartwood Forest arrival clearing",
      layer: "forest",
      kind: "clearing",
      shape: "circle",
      circle: { cx: 0, cz: 500, r: 20 },
      status: "live",
      fill: "#e7dfc1",
      stroke: "#a9a27e",
      summary: "Tree-free landing clearing for the Heartwood Forest fast-travel pad at (0, 500).",
      details: ["TravelConfig position (0, 0, 500), yaw 180, arrival height 3.2.", "ForestService keeps trees/caches out to a 24-stud radius (visible clearing disc shown at r = 20)."]
    },
    {
      id: "grove-clearing",
      name: "Heartwood Grove clearing",
      layer: "forest",
      kind: "clearing",
      shape: "circle",
      circle: { cx: 70, cz: 545, r: 25 },
      status: "live",
      fill: "#f8ecc4",
      stroke: "#c1903e",
      summary: "A ring of standing stones around an ancient glowing Heartwood tree, with a readable signpost.",
      details: [
        "Discoverable forest feature at (70, 0, 545).",
        "A straight 5-wide sandy GrovePath (7 level segments) runs from the arrival (0, 500) to the grove; the HEARTWOOD GROVE signpost stands 82% of the way along it.",
        "Sand clearing patches cover the grove (5×5 cell apron, 5.4-stud spacing); trees/caches stay outside a 26-stud radius.",
        "Seven standing stones ring the ancient tree at radius 11; the shrine prompt reads Inspect Heartwood Shrine / Whispering Heartwood."
      ]
    },

    /* ------------------------------------------------------------------ *
     * Border mountain ring (land sides only; ocean stays open)
     * ------------------------------------------------------------------ */
    {
      id: "west-border-ridge",
      name: "West Border Ridge",
      layer: "mountains",
      kind: "ridge",
      shape: "rect",
      rect: { minX: -680, maxX: -592, minZ: -95, maxZ: 680 },
      status: "live",
      fill: "#8d8b83",
      stroke: "#5f5d57",
      label: { text: "WEST RIDGE", sub: "95–130 studs · 7 sample peaks", size: "sm", x: -636, z: 265 },
      summary: "Tall border mountain wall along the west (left/−X) edge, from the coast-side land boundary down to the south forest ridge.",
      details: [
        "TerrainBuilder sample peaks run down x ≈ −652 from z −40 to z 650 (7 peaks, raw 106–130 studs); tile smoothing lands tops in the 95–130-stud band.",
        "No ridge over the ocean: the heightfield tapers to zero by z = −95, where the coast exclusion ends.",
        "Broad foothill aprons (30% of peak height, out to 1.9× cone radius) let Westwood Belt forest climb the approaches.",
        "Peaks are substantially taller than every interior mountain (95–130 studs vs 81 for Main Cliff)."
      ]
    },
    {
      id: "east-border-ridge",
      name: "East Border Ridge",
      layer: "mountains",
      kind: "ridge",
      shape: "rect",
      rect: { minX: 628, maxX: 680, minZ: -90, maxZ: 592 },
      status: "live",
      fill: "#8d8b83",
      stroke: "#5f5d57",
      label: { text: "EAST RIDGE", sub: "95–130 studs · 7 sample peaks", size: "sm", x: 654, z: 265 },
      summary: "Tall border mountain wall along the east (right/+X) edge, kept outside the outer homestead lots (right edge x ≈ 624).",
      details: [
        "TerrainBuilder sample peaks run down x ≈ 664 from z −40 to z 650 (7 peaks, raw 120–142 studs).",
        "Asymmetric cones use a short west radius (50) so the base stays east of the rightmost homestead lots; the long east radius runs off the map extent.",
        "No ridge over the ocean: the heightfield tapers to zero by z = −90..−95."
      ]
    },
    {
      id: "south-border-ridge",
      name: "South Border Ridge",
      layer: "mountains",
      kind: "ridge",
      shape: "rect",
      rect: { minX: -680, maxX: 680, minZ: 592, maxZ: 680 },
      status: "live",
      fill: "#8d8b83",
      stroke: "#5f5d57",
      label: { text: "BORDER MOUNTAIN RING  ·  95–130 STUDS", sub: "West + south (forest side) + east land edges only · coast stays open", size: "md", x: 0, z: 669 },
      summary: "The tallest range of the map: a broad mountain wall closing the forest/bottom (+Z) side of the valley.",
      details: [
        "TerrainBuilder adds 27 border peaks across the land sides: 11 along the forest-side +Z wall (x −600..550), 7 down the west edge (z −40..650), 7 down the east edge (z −40..650), and 2 corner massifs at (−615, 618) and (615, 618).",
        "Raw peak heights are ~104–142 studs and tile smoothing brings tops into the 95–130-stud band, with broad bases and walkable foothill aprons.",
        "The coast/ocean side (−Z) has no border mountains: land heights taper to zero by z = −95.",
        "Terrain stays a single non-overlapping tiled heightfield; surfaceAt remains accurate up to ~110+ studs elevation."
      ]
    }
  ],

  /* Flat-ground exclusions returned by WorldLayout.getExclusions(). Toggled by
   * the "planning" layer. Order mirrors WorldLayout.luau. */
  exclusions: [
    { id: "ex-farm", name: "Farm, spawn & working yard", rect: { minX: -55, maxX: 55, minZ: -55, maxZ: 55 }, summary: "WorldLayout.getExclusions() #1 — flat farm / spawn ground." },
    { id: "ex-market", name: "Market square & stalls", rect: { minX: -48, maxX: 48, minZ: 149, maxZ: 211 }, summary: "WorldLayout.getExclusions() #2 — market plaza plus 8-stud apron margin." },
    { id: "ex-avenue", name: "Farm–market tree-lined avenue", rect: { minX: -18, maxX: 18, minZ: 20, maxZ: 162 }, summary: "WorldLayout.getExclusions() #3 — avenue corridor between farm and market." },
    { id: "ex-lane", name: "Farm–shelter lane", rect: { minX: 20, maxX: 192, minZ: -8, maxZ: 8 }, summary: "WorldLayout.getExclusions() #4 — straight lane from farm edge to homestead entry." },
    { id: "ex-shelters", name: "Homestead neighbourhood", rect: { minX: 160, maxX: 624, minZ: -232, maxZ: 374 }, summary: "WorldLayout.getExclusions() #5 — flat district containing all 12 lots and paved lanes." },
    { id: "ex-cliffside", name: "Cliffside Terrace expansion farm", rect: { minX: 28, maxX: 76, minZ: -100, maxZ: -56 }, summary: "WorldLayout.getExclusions() #6 — flat terrace for the 6-plot expansion farm." },
    { id: "ex-coastal", name: "Coastal Orchard expansion farm", rect: { minX: -84, maxX: -28, minZ: -108, maxZ: -64 }, summary: "WorldLayout.getExclusions() #7 — flat orchard ground for the 8-plot expansion farm." },
    { id: "ex-mountain", name: "Mountain range basin", rect: { minX: -262, maxX: -30, minZ: -164, maxZ: 166 }, summary: "WorldLayout.getExclusions() #8 — flat basin for the Main Cliff, satellite peaks, and trails." },
    { id: "ex-coast", name: "Coast, beach, pier & sea", rect: { minX: -600, maxX: 600, minZ: -650, maxZ: -95 }, summary: "WorldLayout.getExclusions() #9 — keeps terrain tiles off the coast and open water." }
  ],

  /* ------------------------------------------------------------------ *
   * Peaks
   * width/depth are the base tier footprint in studs (X/Z).
   * height is total stacked tier height above the flat basin.
   * ------------------------------------------------------------------ */
  peaks: [
    {
      id: "main-cliff",
      name: "Main Cliff",
      kind: "main",
      status: "live",
      x: -179,
      z: 20,
      width: 124,
      depth: 96,
      height: 81,
      tiers: 6,
      label: { text: "Main Cliff", sub: "81 studs · 6 tiers" },
      summary: "The landmark terraced cliff with a three-step waterfall cascade, pond, and east-face climbing stairs.",
      details: [
        "Tier footprint starts at 124×96 and steps inward through 106×82, 90×68, 74×56, 60×44, 46×34.",
        "Total tier heights: 15 + 14 + 14 + 13 + 13 + 12 = 81 studs.",
        "Cliff stairs climb the east face; basin trail network loops around the base."
      ]
    },
    {
      id: "north-peak",
      name: "North Peak",
      kind: "satellite",
      status: "live",
      x: -196,
      z: 116,
      width: 84,
      depth: 58,
      height: 46,
      tiers: 4,
      label: { text: "North Peak", sub: "46 studs" },
      summary: "Climbable 4-tier satellite peak in the north of the mountain basin.",
      details: ["Tiers: 14 + 12 + 11 + 9 = 46 studs, base 84×58 at (−196, 116); stairs on the east side."]
    },
    {
      id: "south-peak",
      name: "South Peak",
      kind: "satellite",
      status: "live",
      x: -206,
      z: -103,
      width: 72,
      depth: 50,
      height: 33,
      tiers: 3,
      label: { text: "South Peak", sub: "33 studs" },
      summary: "Climbable 3-tier satellite peak near the coast-side edge of the mountain basin.",
      details: ["Tiers: 12 + 11 + 10 = 33 studs, base 72×50 at (−206, −103); stairs on the east side."]
    },
    {
      id: "east-peak",
      name: "East Peak",
      kind: "satellite",
      status: "live",
      x: -77,
      z: 99,
      width: 52,
      depth: 42,
      height: 27,
      tiers: 3,
      label: { text: "East Peak", sub: "27 studs" },
      summary: "The satellite peak nearest the farm-side entrance trail, on the south-east basin corner.",
      details: ["Tiers: 10 + 9 + 8 = 27 studs, base 52×42 at (−77, 99); stairs on the east side."]
    },
    {
      id: "south-east-peak",
      name: "South-East Peak",
      kind: "satellite",
      status: "live",
      x: -114,
      z: -64,
      width: 44,
      depth: 36,
      height: 15,
      tiers: 2,
      label: { text: "South-East Peak", sub: "15 studs" },
      summary: "Small two-tier climb beside the South Crag spur trail.",
      details: ["Tiers: 8 + 7 = 15 studs, base 44×36 at (−114, −64); stairs on the east side."]
    },
    {
      id: "entrance-foothill",
      name: "Entrance Foothill",
      kind: "foothill",
      status: "live",
      x: -74,
      z: -20,
      width: 28,
      depth: 24,
      height: 7,
      tiers: 2,
      label: { text: "Foothill", sub: "7 studs" },
      summary: "A small first climb near the Mountain Cliff sign and mountain travel pad.",
      details: ["Tiers: 4 + 3 = 7 studs, base 28×24 at (−74, −20)."]
    },
    {
      id: "interior-sw-knoll",
      name: "South-West Knoll",
      kind: "satellite",
      status: "live",
      x: -238,
      z: -142,
      width: 44,
      depth: 36,
      height: 24,
      tiers: 3,
      label: { text: "South-West Knoll", sub: "24 studs" },
      summary: "New three-tier interior peak in the south-west pocket of the mountain basin.",
      details: ["Tiers: 9 + 8 + 7 = 24 studs, base 44×36 at (−238, −142); clear of trails, forage, stairs, and pond."]
    },
    {
      id: "interior-ne-knoll",
      name: "North-East Knoll",
      kind: "satellite",
      status: "live",
      x: -135,
      z: 140,
      width: 42,
      depth: 34,
      height: 21,
      tiers: 3,
      label: { text: "North-East Knoll", sub: "21 studs" },
      summary: "New three-tier interior peak in the north-east pocket of the mountain basin.",
      details: ["Tiers: 8 + 7 + 6 = 21 studs, base 42×34 at (−135, 140); clear of the basin loop and forage nodes."]
    },
    {
      id: "interior-east-basin-peak",
      name: "East Basin Peak",
      kind: "satellite",
      status: "live",
      x: -58,
      z: 142,
      width: 44,
      depth: 34,
      height: 24,
      tiers: 3,
      label: { text: "East Basin Peak", sub: "24 studs" },
      summary: "New three-tier interior peak near the farm-side north-east basin edge.",
      details: ["Tiers: 10 + 8 + 6 = 24 studs, base 44×34 at (−58, 142); clear of trails and the Mountain District edge."]
    },
    {
      id: "interior-nw-knoll",
      name: "North-West Knoll",
      kind: "satellite",
      status: "live",
      x: -240,
      z: 150,
      width: 38,
      depth: 28,
      height: 21,
      tiers: 3,
      label: { text: "North-West Knoll", sub: "21 studs" },
      summary: "New three-tier interior peak in the north-west corner of the basin.",
      details: ["Tiers: 9 + 7 + 5 = 21 studs, base 38×28 at (−240, 150); clear of the basin trail and forage."]
    },
    {
      id: "interior-beachside-crag",
      name: "Beach-side Crag",
      kind: "satellite",
      status: "live",
      x: -80,
      z: -128,
      width: 30,
      depth: 24,
      height: 18,
      tiers: 3,
      label: { text: "Beach-side Crag", sub: "18 studs" },
      summary: "New compact three-tier crag near the beach-side edge of the basin (southBeachCrag in code).",
      details: ["Tiers: 7 + 6 + 5 = 18 studs, base 30×24 at (−80, −128); keeps the South Crag trail and coast forage clear."]
    },
    {
      id: "interior-central-basin-peak",
      name: "Central Basin Peak",
      kind: "satellite",
      status: "live",
      x: -122,
      z: 118,
      width: 36,
      depth: 28,
      height: 22,
      tiers: 3,
      label: { text: "Central Basin Peak", sub: "22 studs" },
      summary: "New three-tier interior peak in the middle of the north basin.",
      details: ["Tiers: 9 + 7 + 6 = 22 studs, base 36×28 at (−122, 118); clear of the loop trail, East Peak spur, forage, and pond."]
    },

    /* Border ring: 27 tall land-side ridge peaks implemented in TerrainBuilder. */
    { id: "border-w1", name: "West Ridge 1", kind: "border", status: "live", x: -642, z: -42, width: 120, depth: 96, height: 102, tiers: 4, summary: "Coast-side shoulder of the west border ridge." },
    { id: "border-w2", name: "West Ridge 2", kind: "border", status: "live", x: -636, z: 86, width: 126, depth: 100, height: 118, tiers: 4, summary: "Broad west ridge peak above the Westwood Belt." },
    { id: "border-w3", name: "West Ridge 3", kind: "border", status: "live", x: -645, z: 218, width: 136, depth: 104, height: 126, tiers: 4, summary: "Tallest sample peak on the west border ridge." },
    { id: "border-w4", name: "West Ridge 4", kind: "border", status: "live", x: -633, z: 348, width: 122, depth: 98, height: 112, tiers: 4, summary: "Mid-south peak of the west ridge." },
    { id: "border-w5", name: "West Ridge 5", kind: "border", status: "live", x: -641, z: 474, width: 130, depth: 100, height: 124, tiers: 4, summary: "West ridge peak overlooking Heartwood Forest." },
    { id: "border-sw-corner", name: "South-West Corner", kind: "border", status: "live", x: -640, z: 602, width: 132, depth: 104, height: 108, tiers: 4, summary: "Corner mass joining the west and south border ridges." },
    { id: "border-s1", name: "South Ridge 1", kind: "border", status: "live", x: -534, z: 638, width: 128, depth: 102, height: 112, tiers: 4, summary: "West shoulder of the south border ridge." },
    { id: "border-s2", name: "South Ridge 2", kind: "border", status: "live", x: -408, z: 648, width: 138, depth: 104, height: 124, tiers: 4, summary: "South ridge peak behind Heartwood Forest." },
    { id: "border-s3", name: "South Ridge 3", kind: "border", status: "live", x: -284, z: 634, width: 122, depth: 100, height: 104, tiers: 4, summary: "South ridge saddle toward the forest center." },
    { id: "border-s4", name: "South Ridge 4", kind: "border", status: "live", x: -156, z: 644, width: 140, depth: 104, height: 130, tiers: 4, summary: "Tallest sample peak of the south border ring." },
    { id: "border-s5", name: "South Ridge 5", kind: "border", status: "live", x: -30, z: 636, width: 126, depth: 100, height: 114, tiers: 4, summary: "South ridge peak near the Heartwood Forest center line." },
    { id: "border-s6", name: "South Ridge 6", kind: "border", status: "live", x: 96, z: 646, width: 136, depth: 104, height: 126, tiers: 4, summary: "South ridge peak east of Heartwood Grove." },
    { id: "border-s7", name: "South Ridge 7", kind: "border", status: "live", x: 222, z: 634, width: 124, depth: 100, height: 108, tiers: 4, summary: "South ridge peak above the outer homestead edge." },
    { id: "border-s8", name: "South Ridge 8", kind: "border", status: "live", x: 348, z: 646, width: 136, depth: 104, height: 122, tiers: 4, summary: "Broad south ridge peak." },
    { id: "border-s9", name: "South Ridge 9", kind: "border", status: "live", x: 472, z: 636, width: 126, depth: 100, height: 110, tiers: 4, summary: "South-east shoulder of the border ridge." },
    { id: "border-se-corner", name: "South-East Corner", kind: "border", status: "live", x: 594, z: 644, width: 132, depth: 104, height: 118, tiers: 4, summary: "Corner mass joining the south and east border ridges." },
    { id: "border-e1", name: "East Ridge 1", kind: "border", status: "live", x: 656, z: 500, width: 122, depth: 98, height: 114, tiers: 4, summary: "South-east peak of the east border ridge." },
    { id: "border-e2", name: "East Ridge 2", kind: "border", status: "live", x: 656, z: 372, width: 126, depth: 100, height: 122, tiers: 4, summary: "East ridge peak outside the outer homestead lots." },
    { id: "border-e3", name: "East Ridge 3", kind: "border", status: "live", x: 660, z: 242, width: 124, depth: 100, height: 124, tiers: 4, summary: "Tallest sample peak on the east border ridge." },
    { id: "border-e4", name: "East Ridge 4", kind: "border", status: "live", x: 654, z: 112, width: 122, depth: 98, height: 116, tiers: 4, summary: "East ridge peak east of the orchard and outer lots." },
    { id: "border-e5", name: "East Ridge 5", kind: "border", status: "live", x: 656, z: -12, width: 118, depth: 96, height: 102, tiers: 4, summary: "Coast-side shoulder of the east border ridge; stops before the ocean." }
  ],

  /* ------------------------------------------------------------------ *
   * Paths and routes
   * points: [[x, z], ...]
   * ------------------------------------------------------------------ */
  paths: [
    { id: "avenue", name: "Farm–Market Avenue", layer: "routes", kind: "road", status: "live", width: 11, color: "#e6c98f", points: [[0, 21], [0, 158]], summary: "Tree-lined sand avenue from the farm gate to Market Plaza; hedges and lamps at x ±12.", details: ["Trail segment from (0, 24) to (0, 147), then the 18-wide market apron and plaza."] },
    { id: "east-lane", name: "Farm–Homestead Lane", layer: "routes", kind: "lane", status: "live", width: 11, color: "#e6c98f", points: [[21, 0], [250, 0]], summary: "Straight east lane from the farm edge (x 24) to the first homestead lot at (250, 0).", details: ["Gate sign SHELTER LANE sits at x 188 on the centerline; hanging lamps alternate sides.", "TravelConfig Homestead fallback position is (222, 0); actual arrivals resolve per player outside their own lot."] },
    { id: "farm-path-ns", name: "Farm cross-path (N–S)", layer: "routes", kind: "farm", status: "live", width: 4, color: "#e6c98f", points: [[0, -21], [0, 21]], summary: "Gravel farm path through spawn landing between the starter beds.", details: ["4 wide × 42 long segment centered at (0, 0); overlays the 13×13 cobble landing."] },
    { id: "farm-path-w", name: "Farm cross-path (west)", layer: "routes", kind: "farm", status: "live", width: 3, color: "#e6c98f", points: [[-21, 0], [-2, 0]], summary: "West arm of the farm cross-path at z = 0.", details: ["Horizontal sand crossbars at z = ±6 span x −21..−2.2 and 2.2..21."] },
    { id: "farm-path-e", name: "Farm cross-path (east)", layer: "routes", kind: "farm", status: "live", width: 3, color: "#e6c98f", points: [[2, 0], [21, 0]], summary: "East arm of the farm cross-path at z = 0.", details: ["Horizontal sand crossbars at z = ±6 span x −21..−2.2 and 2.2..21."] },
    { id: "lane-shelter-h1", name: "Homestead lane (north row)", layer: "routes", kind: "lane", status: "live", width: 5, color: "#e6c98f", points: [[238, -71], [546, -71]], summary: "East–west lane between the coast-side lots and the center row.", details: ["5 wide; centerline at z = −71 (−142 + 0.5×142), spanning x 238..546."] },
    { id: "lane-shelter-h2", name: "Homestead lane (center row)", layer: "routes", kind: "lane", status: "live", width: 5, color: "#e6c98f", points: [[238, 71], [546, 71]], summary: "East–west lane between the center lots and the forest-side row.", details: ["5 wide; centerline at z = 71, spanning x 238..546."] },
    { id: "lane-shelter-h3", name: "Homestead lane (south row)", layer: "routes", kind: "lane", status: "live", width: 5, color: "#e6c98f", points: [[238, 213], [546, 213]], summary: "East–west lane below the third row of lots, opening toward Heartwood Forest.", details: ["5 wide; centerline at z = 213, spanning x 238..546."] },
    { id: "lane-shelter-v1", name: "Homestead lane (west grid)", layer: "routes", kind: "lane", status: "live", width: 5, color: "#e6c98f", points: [[321, -213], [321, 284]], summary: "North–south lane between the first and second lot columns.", details: ["5 wide; centerline at x = 321, spanning z −213..284."] },
    { id: "lane-shelter-v2", name: "Homestead lane (east grid)", layer: "routes", kind: "lane", status: "live", width: 5, color: "#e6c98f", points: [[463, -213], [463, 284]], summary: "North–south lane between the second and third lot columns.", details: ["5 wide; centerline at x = 463, spanning z −213..284."] },
    { id: "trail-mountain-entrance", name: "Mountain Cliff entrance trail", layer: "routes", kind: "trail", status: "live", width: 6, color: "#d9c7a4", points: [[-34, 15], [-52, 12], [-78, 5], [-90, -2], [-96, -15]], summary: "Gravel approach from the MOUNTAIN CLIFF sign into the basin.", details: ["6-wide packed trail with slate edging; flattened at the basin base."] },
    { id: "trail-mountain-loop", name: "Mountain basin loop", layer: "routes", kind: "trail", status: "live", width: 6, color: "#d9c7a4", points: [[-96, -15], [-110, -38], [-140, -40], [-140, -52], [-180, -55], [-225, -50], [-242, -20], [-240, 20], [-238, 60], [-228, 78], [-205, 84], [-160, 84], [-144, 84], [-137, 99]], summary: "Looping trail around the basin, linking the main cliff foot, satellite stairs, and forage spots.", details: ["Links the South Crag spur at (−180, −55) and the East Peak spur at (−110, −38)."] },
    { id: "trail-mountain-south-spur", name: "South Crag spur", layer: "routes", kind: "trail", status: "live", width: 5, color: "#d9c7a4", points: [[-180, -55], [-160, -55], [-158, -70], [-158, -98], [-158, -119]], summary: "Branch from the basin loop toward the SOUTH CRAG sign and coast-side trail end.", details: ["Signpost SOUTH CRAG at (−158, −66), yaw 180."] },
    { id: "trail-mountain-east-spur", name: "East Peak spur", layer: "routes", kind: "trail", status: "live", width: 5, color: "#d9c7a4", points: [[-58, 10], [-52, 38], [-45, 64], [-36, 86]], summary: "Branch heading south-east toward the East Peak / foothill side of the basin.", details: ["5-wide packed trail with slate edging."] },
    { id: "trail-mountain-southeast-spur", name: "Mountain Pass spur", layer: "routes", kind: "trail", status: "live", width: 5, color: "#d9c7a4", points: [[-110, -38], [-85, -38], [-79, -74]], summary: "Short branch from the basin loop toward the MOUNTAIN PASS sign.", details: ["Signpost MOUNTAIN PASS at (−108, −34), yaw −135."] },
    { id: "grove-footpath", name: "Grove footpath", layer: "routes", kind: "guide", status: "live", width: 5, color: "#e8d39a", points: [[0, 500], [70, 545]], summary: "Straight 5-wide sandy GrovePath laid in seven level segments from the Heartwood Forest arrival clearing to the Heartwood Grove.", details: ["Follows the arrival→grove centreline (0, 500) → (70, 545), length ≈ 83 studs; seated on raycast ground and split into 7 segments so it follows the foothill slope.", "Trees and wild material caches keep clear of the path (6-stud forest corridor); the HEARTWOOD GROVE signpost stands 82% along it at ≈ (57.4, 536.9)."] }
  ],

  /* Invisible ocean barrier walls (expansion; draws with the "expansion" layer). */
  oceanBarriers: [
    { id: "shore-west", name: "Shoreline safety barrier (west)", status: "live", points: [[-680, -166], [-6.4, -166]], thickness: 1, height: 16, summary: "Invisible CanCollide OceanBarrier wall (16 studs tall) along the shoreline at z = −166 from x −680 to −6.4, stopping play at the wet-sand edge west of the pier. CanTouch=false, CanQuery=false." },
    { id: "shore-east", name: "Shoreline safety barrier (east)", status: "live", points: [[6.4, -166], [680, -166]], thickness: 1, height: 16, summary: "Invisible 16-stud OceanBarrier wall at z = −166 from x 6.4 to 680 east of the pier. Leaves a 12.8-stud gap around the 12-wide pier deck (x −6.4..6.4) so players can walk out over the water and fish." },
    { id: "pier-end", name: "Pier end barrier", status: "live", points: [[-7, -212], [7, -212]], thickness: 1, height: 16, summary: "Invisible 14-wide OceanBarrier at z = −212 just past the pier deck end (z −206), closing the pier pocket at the far side of the ferry berth." },
    { id: "pier-west-side", name: "Pier west side barrier", status: "live", points: [[-7, -212], [-7, -166]], thickness: 1, height: 16, summary: "Invisible side wall at x = −7 spanning z −212..−166 just outside the 12-wide pier deck so nobody can step off the side into deep water." },
    { id: "pier-east-side", name: "Pier east side barrier", status: "live", points: [[7, -212], [7, -166]], thickness: 1, height: 16, summary: "Invisible side wall at x = 7 spanning z −212..−166 just outside the pier deck, closing the pier pocket." },
    { id: "outer-west", name: "Outer ocean limit (west)", status: "live", points: [[-690, -166], [-690, -1100]], thickness: 1, height: 16, summary: "Invisible OceanBarrier side wall at x = −690 spanning z −1100..−166, keeping players inside the expanded ocean perimeter." },
    { id: "outer-east", name: "Outer ocean limit (east)", status: "live", points: [[690, -166], [690, -1100]], thickness: 1, height: 16, summary: "Invisible OceanBarrier side wall at x = 690 spanning z −1100..−166, keeping players inside the expanded ocean perimeter." },
    { id: "outer-south", name: "Outer ocean limit (far side)", status: "live", points: [[-690, -1100], [690, -1100]], thickness: 1, height: 16, summary: "Invisible 1380-wide OceanBarrier at z = −1100 closing the ocean perimeter box (x ±690, z −1100..−166). Draw is clamped to the map plate edge for legibility." }
  ],

  /* ------------------------------------------------------------------ *
   * Markers
   * layer: travel | poi | expansion | forage
   * showLabel: true draws an always-visible label on the map.
   * ------------------------------------------------------------------ */
  markers: [
    /* ---- Fast-travel destinations (TravelConfig) ---- */
    {
      id: "travel-farm", name: "Farm", layer: "travel", kind: "travel", status: "live",
      x: 0, z: 20, showLabel: true, label: { text: "Farm", sub: "order 1 · yaw 0" },
      destination: { id: "farm", Icon: "sprout", Order: 1, Yaw: 0, Position: [0, 20], AccentColor: [99, 132, 79] },
      summary: "Fast-travel landing just north of the farm landing along the avenue.",
      details: ["Display name: Farm", "Subtitle: Crop plots, spawn, and the farmyard", "Position (0, 0, 20), yaw 0, order 1, icon key \"sprout\".", "Spawn landing and starter plots sit 20 studs farther at (0, 0)."]
    },
    {
      id: "travel-homestead", name: "Homestead", layer: "travel", kind: "travel", status: "live",
      x: 222, z: 0, showLabel: true, label: { text: "Homestead", sub: "per-own-lot" },
      destination: { id: "homestead", Icon: "cottage", Order: 2, Yaw: 180, Position: [222, 0], AccentColor: [121, 150, 112] },
      summary: "Fallback config pad on the lane; server resolves each traveller's own lot and lands 16 studs outside their gate.",
      details: ["Display name: Homestead", "Subtitle: Your shelter, yard, and guestbook", "Config fallback (222, 0, 0); TravelService calls ShelterService.getTravelPoint(player) for the real arrival.", "Arrival sits HOMESTEAD_ARRIVAL_OUTSIDE_FRONT = 16 studs outside the pad front, on the ground, facing yaw 180 through the gate."]
    },
    {
      id: "travel-market", name: "Market Plaza", layer: "travel", kind: "travel", status: "live",
      x: 0, z: 150, showLabel: true, label: { text: "Market Plaza", sub: "order 3 · yaw 180" },
      destination: { id: "market", Icon: "market", Order: 3, Yaw: 180, Position: [0, 150], AccentColor: [195, 158, 72] },
      summary: "Fast-travel landing at the south gate/apron of Market Plaza.",
      details: ["Display name: Market Plaza", "Subtitle: Seed Shop, Selling Stand, and carpentry", "Position (0, 0, 150), yaw 180, order 3, icon key \"market\"."]
    },
    {
      id: "travel-mountain", name: "Mountain Cliff", layer: "travel", kind: "travel", status: "live",
      x: -70, z: 20, showLabel: true, label: { text: "Mountain Cliff", sub: "order 4 · yaw 90" },
      destination: { id: "mountain", Icon: "mountain", Order: 4, Yaw: 90, Position: [-70, 20], AccentColor: [104, 128, 88] },
      summary: "Fast-travel landing near the basin mouth and entrance foothill.",
      details: ["Display name: Mountain Cliff", "Subtitle: Terraced peaks, gravel trails, and mountain forage", "Position (−70, 0, 20), yaw 90, order 4, icon key \"mountain\"."]
    },
    {
      id: "travel-coast", name: "Coast & Pier", layer: "travel", kind: "travel", status: "live",
      x: 0, z: -160, showLabel: true, label: { text: "Coast & Pier", sub: "order 5 · yaw 0" },
      destination: { id: "coast", Icon: "wave", Order: 5, Yaw: 0, Position: [0, -160], AccentColor: [64, 140, 160] },
      summary: "Fast-travel landing on the wet sand at the pier approach.",
      details: ["Display name: Coast & Pier", "Subtitle: Beach, lanterns, and the fishing pier", "Position (0, 0, −160), yaw 0, order 5, icon key \"wave\"."]
    },
    {
      id: "travel-ferry", name: "Ferry Landing", layer: "travel", kind: "travel", status: "live",
      x: 0, z: -188, showLabel: true, label: { text: "Ferry Landing", sub: "order 6 · yaw 0" },
      destination: { id: "ferry", Icon: "ferry", Order: 6, Yaw: 0, Position: [0, -188], AccentColor: [195, 158, 72] },
      summary: "Fast-travel landing on the pier deck beside the Ferryman's berth.",
      details: ["Display name: Ferry Landing", "Subtitle: The Ferryman berths at the pier end when docked", "Position (0, 0, −188), yaw 0, order 6, icon key \"ferry\".", "Ferryman NPC at (3.2, −193); boat at (13, −194)."]
    },
    {
      id: "travel-forest", name: "Heartwood Forest", layer: "travel", kind: "travel", status: "live",
      x: 0, z: 500, showLabel: true, label: { text: "Heartwood Forest", sub: "order 7 · yaw 180 · NEW" },
      destination: { id: "forest", Icon: "pine", Order: 7, Yaw: 180, Position: [0, 500], AccentColor: [84, 116, 86] },
      summary: "New fast-travel destination landing in a tree-free clearing deep in the mixed forest.",
      details: ["Display name: Heartwood Forest", "Subtitle: Forest trails, chop-able timber, and a hidden grove", "Position (0, 0, 500), yaw 180, order 7, icon key \"pine\" (new semantic key in the travel icon renderer).", "Arrival clearing keeps forest trees and caches 24 studs clear; the visible landing disc is r = 20 and choppable trees form a dense ring around it."]
    },

    /* ---- Landmarks, shops, signs, and services ---- */
    { id: "spawn-landing", name: "Spawn Landing", layer: "poi", kind: "landmark", status: "live", x: 0, z: 0, showLabel: true, label: { text: "Spawn landing", sub: "cobble pad · farm cross-path" }, summary: "Player spawn and farmyard hub at (0, 0), ringed by the six starter plots.", details: ["13×13 cobble landing centered on (0, 0); the farm sign, scarecrow, crates, barrel, and compost bin frame the yard."] },
    { id: "seed-shop", name: "Seed Shop · Moss", layer: "poi", kind: "shop", status: "live", x: -28, z: 180, showLabel: true, label: { text: "Seed Shop", sub: "Moss · seeds & starts" }, summary: "Left market stall at (−28, 180); press E to browse seeds and starts.", details: ["Stall footprint 8×4 (plus awning and mat), signboard SEED SHOP / Seeds & Starts.", "Vendor Moss (Seed Keeper) stands in front at (−28, 183.8), facing the plaza."] },
    { id: "selling-stand", name: "Selling Stand · Fern", layer: "poi", kind: "shop", status: "live", x: 0, z: 180, showLabel: true, label: { text: "Selling Stand", sub: "Fern · crops & goods" }, summary: "Center market stall at (0, 180); sells crops, forage, fish, and rare finds, with per-item locks and Sell All protection.", details: ["Stall signboard SELLING STAND / Fresh Harvests.", "Vendor Fern (Cove Seller) stands in front at (0, 183.8).", "Protect Upgrade Materials toggle mirrors Settings."] },
    { id: "carpentry-stand", name: "Carpentry Stand", layer: "poi", kind: "shop", status: "live", x: 28, z: 180, showLabel: true, label: { text: "Carpentry Stand", sub: "craft furniture · coins + mats" }, summary: "Right market stall at (28, 180) for crafting furniture now and after the expansion.", details: ["Uses the existing BuyFurniture remote; server validates proximity, coin fee (Price), and material requirements (CraftCost).", "Expansion adds material consumption, missing-material error toasts, a Craft button, cost rows, and four new indoor pieces.", "Also crafts the existing yard furniture: campfire, lantern, chair, tea table, rug, herb rack, wind chime, koi pond."] },
    { id: "market-gate-sign", name: "Market Gate Sign", layer: "poi", kind: "sign", status: "live", x: 0, z: 147, showLabel: false, label: { text: "SALT PINE MARKET gate" }, summary: "Raised, double-sided gate sign over the south entrance: SALT PINE MARKET / SEED SHOP / SELLING STAND / CARPENTRY.", details: ["Gate sign spans the plaza approach; Travel Market lands just beyond it at (0, 150)."] },
    { id: "farm-sign", name: "Farm Sign", layer: "poi", kind: "sign", status: "live", x: 21.4, z: 7.4, showLabel: false, label: { text: "SALT PINE FARM sign" }, summary: "Hand-painted double-sided board at the farm's east edge: SALT PINE FARM / SIX STARTER BEDS.", details: ["Board center about 8.05 studs above ground, facing west toward the farmyard."] },
    { id: "shelter-gate-sign", name: "Shelter Lane Gate", layer: "poi", kind: "sign", status: "live", x: 188, z: 0, showLabel: false, label: { text: "SHELTER LANE gate" }, summary: "Double-sided timber gate sign framing the lane into the homestead neighbourhood.", details: ["Reads SHELTER LANE / YOUR COZY YARD; flanked by planters at (190, ±13)."] },
    { id: "deed-cliffside", name: "Cliffside Deed Sign", layer: "poi", kind: "sign", status: "live", x: 52, z: -58, showLabel: false, label: { text: "Cliffside Terrace deed" }, summary: "Deed board in front of Cliffside Terrace, facing the approach.", details: ["Claims the 6-plot terrace for 300 coins + 4 Driftwood."] },
    { id: "deed-coastal", name: "Coastal Deed Sign", layer: "poi", kind: "sign", status: "live", x: -56, z: -70, showLabel: false, label: { text: "Coastal Orchard deed" }, summary: "Curb-side deed board in front of Coastal Orchard, facing the approach.", details: ["Claims the 8-plot orchard for 650 coins + 3 Moon Shell."] },
    { id: "sign-mountain-cliff", name: "MOUNTAIN CLIFF Sign", layer: "poi", kind: "sign", status: "live", x: -34, z: 15, showLabel: false, label: { text: "MOUNTAIN CLIFF sign" }, summary: "Trailhead signpost near the mountain travel landing, facing the approach.", details: ["Reads MOUNTAIN CLIFF, yaw −90."] },
    { id: "sign-mountain-pass", name: "MOUNTAIN PASS Sign", layer: "poi", kind: "sign", status: "live", x: -108, z: -34, showLabel: false, label: { text: "MOUNTAIN PASS sign" }, summary: "Trailside signpost at the basin loop branch.", details: ["Reads MOUNTAIN PASS, yaw −135, facing the incoming path."] },
    { id: "sign-south-crag", name: "SOUTH CRAG Sign", layer: "poi", kind: "sign", status: "live", x: -158, z: -66, showLabel: false, label: { text: "SOUTH CRAG sign" }, summary: "Signpost where the basin loop turns down the South Crag spur.", details: ["Reads SOUTH CRAG, yaw 180."] },
    { id: "cascade-pond", name: "Cascade Pond", layer: "poi", kind: "landmark", status: "live", x: -100, z: 10, showLabel: true, label: { text: "Cascade Pond", sub: "3-step waterfall" }, summary: "Pond and boulders at the east foot of Main Cliff, fed by a three-step waterfall cascade.", details: ["Cascade drops from the cliff tiers into a bright shallow pond near (−100, 10).", "Surrounded by rim stones and boulders; stays clear of trails and the new interior peaks."] },
    { id: "pier-fishing-spot", name: "Fishing Pier", layer: "poi", kind: "dock", status: "live", x: 0, z: -176, showLabel: false, label: { text: "Fishing Pier" }, summary: "Fishing access along the 52-stud pier deck; lanterns and rails line both sides.", details: ["Water parts tagged FishingZone include the beach shelves and deep-sea sheets.", "Pier deck spans z −206..−154, x ±6."] },
    { id: "traveling-ferryman", name: "Traveling Ferryman", layer: "poi", kind: "service", status: "live", x: 3.2, z: -193, showLabel: true, label: { text: "Traveling Ferryman", sub: "docks 300s · away 75s" }, summary: "Rotating dock vendor at the pier end: featured crops, fish, forage, and two exclusive items per visit.", details: ["NPC at (3.2, 3.3, −193); boat hull at (13, 0.4, −194); prompt radius 18.", "Schedule: docked 300s, away 75s, initial delay 15s.", "Rare pool: seed_moon_orchid (120), furn_wind_chime (140), furn_koi_pond (260).", "Amber HUD countdown pill appears while docked and links to Ferry Landing."] },

    /* ---- Expansion feature markers ---- */
    {
      id: "heartwood-grove", name: "Heartwood Grove", layer: "expansion", kind: "grove", status: "live",
      x: 70, z: 545, showLabel: true, label: { text: "HEARTWOOD GROVE", sub: "hidden discovery · rare Heartwood Bloom" },
      summary: "A discoverable ring of standing stones around an ancient glowing Heartwood tree, with a HEARTWOOD GROVE signpost.",
      details: [
        "Located at (70, 0, 545) in Heartwood Forest, a straight ~83-stud walk from the travel clearing at (0, 500) along the 5-wide sandy GrovePath.",
        "Seven standing stones ring the ancient tree at radius 11; the signpost at ≈ (57.4, 536.9) reads HEARTWOOD GROVE on both faces.",
        "Inspect Heartwood Shrine prompt on Whispering Heartwood; server validates distance ≤ 18 studs and journey/Journal state.",
        "First inspection per player grants the unique discovery item rare_heartwood_bloom (Heartwood Bloom, RareFind, Mythic, sell 250, not in normal forage) plus a one-time starter bundle of 4 Heartwood Plank + 2 Pine Resin.",
        "Discovery persists through the Journal entry; later visits give a gentle toast, never a duplicate.",
        "Luminous canopy, warm golden/teal glow, and neon runes make it a visible landmark from the arrival path."
      ]
    },
    {
      id: "cove-bike", name: "Cove Bike", layer: "expansion", kind: "bike", status: "live",
      x: 32, z: 26, showLabel: true, label: { text: "Cove Bike", sub: "Ride Bike [E] · near farm" }, approx: true,
      summary: "A low-poly, server-managed Cove Bike parked near the farm; mount it and ride the trails, then press E to park.",
      details: [
        "Server-only TransportService (no client controller) spawns the parked bike at HOME (32, 26), grounded by raycast, yaw −32°; no save schema change.",
        "Ride Bike prompt (ObjectText: Cove Bike, max distance 10, hold 0, E/X, no line of sight required); only one rider at a time and mount is armed after a 1.5 s delay.",
        "Mounting welds the bike under HumanoidRootPart, disables collision and anchoring on all bike parts, sets Massless, and boosts the rider to WalkSpeed 26 / JumpPower 58 / JumpHeight 8.6.",
        "The same prompt parks the bike in place when armed: restores the rider's previous WalkSpeed/JumpPower/JumpHeight, anchors and settles the bike on the ground, and re-enables its prompt.",
        "Death, respawn, and leaving clean up the mount automatically; death parks it where the rider fell, respawn/leave returns it home. While riding, the player carries the RidingBike attribute."
      ]
    },

    /* ---- Forage nodes (ExplorationService) ---- */
    { id: "forage-mountain-1", name: "Mountain Forage 1", layer: "forage", kind: "forage", status: "live", x: -116, z: 48, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_1; biome Mountain."] },
    { id: "forage-mountain-2", name: "Mountain Forage 2", layer: "forage", kind: "forage", status: "live", x: -200, z: -22, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_2; biome Mountain."] },
    { id: "forage-mountain-3", name: "Mountain Forage 3", layer: "forage", kind: "forage", status: "live", x: -150, z: 52, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_3; biome Mountain."] },
    { id: "forage-mountain-4", name: "Mountain Forage 4", layer: "forage", kind: "forage", status: "live", x: -180, z: 42, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_4; biome Mountain."] },
    { id: "forage-mountain-5", name: "Mountain Forage 5", layer: "forage", kind: "forage", status: "live", x: -190, z: 20, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_5; biome Mountain."] },
    { id: "forage-mountain-6", name: "Mountain Forage 6", layer: "forage", kind: "forage", status: "live", x: -168, z: 136, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_6; biome Mountain."] },
    { id: "forage-mountain-7", name: "Mountain Forage 7", layer: "forage", kind: "forage", status: "live", x: -180, z: -84, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_7; biome Mountain."] },
    { id: "forage-mountain-8", name: "Mountain Forage 8", layer: "forage", kind: "forage", status: "live", x: -58, z: 112, summary: "Mountain biome forage node, respawning on the Mountain timer.", details: ["Server id mountain_8; biome Mountain."] },
    { id: "forage-coast-1", name: "Coast Forage 1", layer: "forage", kind: "forage", status: "live", x: -60, z: -125, summary: "Coast biome forage node, respawning on the Coast timer.", details: ["Server id coast_1; biome Coast."] },
    { id: "forage-coast-2", name: "Coast Forage 2", layer: "forage", kind: "forage", status: "live", x: 55, z: -120, summary: "Coast biome forage node, respawning on the Coast timer.", details: ["Server id coast_2; biome Coast."] },
    { id: "forage-coast-3", name: "Coast Forage 3", layer: "forage", kind: "forage", status: "live", x: -20, z: -140, summary: "Coast biome forage node, respawning on the Coast timer.", details: ["Server id coast_3; biome Coast."] },
    { id: "forage-coast-4", name: "Coast Forage 4", layer: "forage", kind: "forage", status: "live", x: 22, z: -150, summary: "Coast biome forage node, respawning on the Coast timer.", details: ["Server id coast_4; biome Coast."] },
    { id: "forage-coast-5", name: "Coast Forage 5 (pier)", layer: "forage", kind: "forage", status: "live", x: 0, z: -185, summary: "Coast biome forage node on the pier deck.", details: ["Server id coast_5; biome Coast; sits on the pier near the ferry berth."] }
  ],

  /* ------------------------------------------------------------------ *
   * Build tracker. Expanded in the side panel with clickable items that
   * focus the matching map features. Manual Studio checks persist locally
   * in the browser (localStorage) — they are never written back to source.
   * ------------------------------------------------------------------ */
  build: {
    phases: [
      {
        id: "live",
        title: "Live in HEAD",
        ref: "e05826f",
        tone: "done",
        description: "Shipped and pushed on main. Automated parse, analyze, and Rojo build are clean.",
        items: [
          { id: "live-world", title: "Core world & flat districts", status: "live", summary: "Farm, market plaza, 12-lot homestead neighborhood, two expansion farms, mountain district, coast and pier.", refs: ["farm", "market-plaza", "shelter-district", "mountain-district", "beach", "pier"] },
          { id: "live-farming", title: "Farming, crops & mutations", status: "live", summary: "Six starter beds, continuous planting, watering, harvest feedback, mutated harvests, and two unlockable expansion farms.", refs: ["farm", "zone-cliffside", "zone-coastal"] },
          { id: "live-economy", title: "Market, stalls & Ferryman", status: "live", summary: "Seed Shop, Selling Stand with locks and Sell All protection, Carpentry Stand, and the rotating docked Ferryman.", refs: ["seed-shop", "selling-stand", "carpentry-stand", "traveling-ferryman"] },
          { id: "live-homestead", title: "Homestead tiers, furniture & move mode", status: "live", summary: "Tent, cabin, and cottage pads with 3-stud furniture grid, placed furniture persistence, move mode, and comfort previews.", refs: ["shelter-district", "travel-homestead"] },
          { id: "live-explore", title: "Mountains, trails, coast & fishing", status: "live", summary: "81-stud Main Cliff, four satellite peaks, stairs, waterfall pond, basin trails, forage nodes, beach, pier, and fishing zones.", refs: ["main-cliff", "north-peak", "south-peak", "east-peak", "south-east-peak", "cascade-pond", "beach", "pier"] },
          { id: "live-polish", title: "Polish pass e05826f", status: "live", summary: "Phone menu with Achievements, tiled non-overlapping terrain, Farm/Homestead fast travel with arrival outside the gate, travel fades, raised double-sided signs, Build action guard, and brighter bought lights (campfire 5.0/24, Fire 5.2/11; lantern 36/18).", refs: ["travel-farm", "travel-homestead", "market-gate-sign", "shelter-gate-sign"] },
          { id: "live-qol", title: "Phase 6 QoL, settings, admin & onboarding", status: "live", summary: "Settings with audio/graphics/first-person toggles, locking & protection, plot card, Brass ring, onboarding, SFX/feedback, held-harvest cosmetic, and schema v7 saves.", refs: ["farm", "travel-market"] }
        ]
      },
      {
        id: "expansion",
        title: "Expansion Pass · implemented",
        ref: "uncommitted · Studio checks pending",
        tone: "done",
        description: "All 12 expansion systems are implemented in code (world, server, and UI); map shapes match the landed build. Commit and the interactive Studio checklist are still pending.",
        items: [
          {
            id: "exp-border-ring",
            title: "Border mountain ring (land sides)",
            status: "live",
            summary: "Tall 95–130 stud ring around the west, south, and east land edges with broad forested foothills; no mountains over the coast or ocean. Interior peaks stay shorter.",
            refs: ["west-border-ridge", "south-border-ridge", "east-border-ridge", "main-cliff"]
          },
          {
            id: "exp-interior-peaks",
            title: "Denser, shorter interior mountains",
            status: "live",
            summary: "Adds 4–6 compact peaks/pinnacles (roughly 18–35 studs) in open basin pockets of the mountain district, keeping the 81-stud Main Cliff tallest inside and every interior peak below the border ring.",
            refs: ["mountain-district", "main-cliff", "north-peak", "south-peak", "east-peak", "south-east-peak", "interior-sw-knoll", "interior-ne-knoll", "interior-east-basin-peak", "interior-nw-knoll", "interior-beachside-crag", "interior-central-basin-peak"]
          },
          {
            id: "exp-ocean",
            title: "Expanded ocean + invisible barrier",
            status: "live",
            summary: "Extends sea-water and sea-floor sheets farther past the map edge (all water stays FishingZone) and adds invisible OceanBarrier collision walls at the shoreline with a clear gap around the pier plus outer ocean limits.",
            refs: ["beach", "pier", "travel-coast", "travel-ferry", "shore-west", "shore-east", "pier-end", "outer-west", "outer-east", "outer-south"]
          },
          {
            id: "exp-forest",
            title: "Dense mixed Heartwood Forest",
            status: "live",
            summary: "Dense forest of broadleaf, tall, wide, pine, birch, cherry, maple, dead trees, bushes, and ferns in varied heights fills the land under and around the border foothills, outside district exclusions. Heartwood Forest travel destination added at (0, 500).",
            refs: ["heartwood-forest", "westwood-belt", "gate-woods", "forest-arrival-clearing", "travel-forest"]
          },
          {
            id: "exp-grove",
            title: "Heartwood Grove discovery",
            status: "live",
            summary: "Ring of standing stones around an ancient glowing Heartwood tree near (70, 545), with a HEARTWOOD GROVE signpost and a server-validated shrine prompt. First inspection grants the unique Mythic rare_heartwood_bloom plus a one-time material bundle and records it in the Journal.",
            refs: ["heartwood-grove", "grove-clearing", "grove-footpath", "travel-forest"]
          },
          {
            id: "exp-axe",
            title: "Woodcutter's Axe + choppable trees",
            status: "live",
            summary: "New standalone tool_axe item (ToolKind Axe, never a ToolsConfig tier). Default and older profiles get one on sanitize. Selected axe gates choppable tree prompts (distance <= 16, per-player cooldown, respawn 28–50s) that yield timber, hardwood, fiber, and resin.",
            refs: ["farm", "forest-arrival-clearing", "heartwood-forest", "travel-forest"]
          },
          {
            id: "exp-caches",
            title: "Wild material caches",
            status: "live",
            summary: "Roughly 50–70 discoverable Wild Material Caches scattered across the map (with a few near paths and districts) give weighted wood/fiber/stone/resin/hardwood rolls, respawn in 26–45s, and grant admin x10 yield.",
            refs: ["heartwood-forest", "westwood-belt", "gate-woods"]
          },
          {
            id: "exp-crafting",
            title: "Material-cost furniture crafting",
            status: "live",
            summary: "Materials (Cedar Timber, Heartwood Plank, Forest Fiber, Pine Resin, River Stone) are a new non-sellable Material category. All furniture definitions gain CraftCost; carpentry validates coin fee + materials, deducts atomically, protects craft mats in Sell All, and a Materials satchel filter shows them. Adds Pine Bed 2×3, Pantry Cupboard 2×1, Framed Cove Painting 1×1, and Pine Dining Table 3×2.",
            refs: ["carpentry-stand", "farm", "heartwood-forest"]
          },
          {
            id: "exp-indoor-build",
            title: "Indoor homestead building",
            status: "live",
            summary: "The floor part of each shelter zone is marked BuildInteriorFloor; ShelterState exposes InteriorMinX/MaxX/MinZ/MaxZ and InteriorFloorY. BuildController raycasts pad + interior floor, draws both grids, and accepts a placement only when all cells fit wholly in the yard or wholly in the interior; move mode works across both.",
            refs: ["shelter-district", "travel-homestead"]
          },
          {
            id: "exp-bike",
            title: "Cove Bike transport",
            status: "live",
            summary: "Server-only TransportService spawns a low-poly Cove Bike near the farm with a Ride Bike prompt. Mounting welds it under HumanoidRootPart and boosts WalkSpeed to 26 / JumpPower to 58; pressing E parks, restores previous stats, and anchors it; death, respawn, and leaving clean up automatically.",
            refs: ["cove-bike", "farm"]
          },
          {
            id: "exp-admin-materials",
            title: "Admin infinite materials",
            status: "live",
            summary: "AdminService.isAdmin plus a 2-second top-up keep every MaterialConfig item at >= 9,999 (single sync only when changed) alongside unlimited coins; unlock toast mentions materials. Passcode remains only in AdminService.",
            refs: ["farm"]
          },
          {
            id: "exp-ui",
            title: "Category icons + expansion UI pass",
            status: "live",
            summary: "Procedural pictograms replace letter glyphs on Phone apps, Travel bubbles, Satchel filter pills (including the new Materials pill), and Journal tabs. Adds material display/tints, furniture CraftCost rows with owned/needed counts and Craft buttons that refresh live, a pine travel icon for Heartwood Forest, and updated guide copy for forest, chopping, caches, crafting, indoor building, and the Cove Bike.",
            refs: ["carpentry-stand", "travel-forest", "heartwood-grove", "cove-bike"]
          }
        ]
      }
    ],
    studioChecks: [
      "Border ridges read as a tall continuous ring on west/south/east, with the coast and ocean completely open and frame rate healthy.",
      "Interior mountain basin feels denser but walkable: added peaks are visibly shorter than border peaks, and existing trails, stairs, forage, waterfall, and pond stay clear.",
      "Ocean extension is seamless in all directions and invisible barriers stop players at the shoreline (except the pier gap) and outer limits.",
      "Forest density and species/height variety look intentional around Heartwood Forest, the foothills, and travel clearings; no trees in districts, houses, roads, or water.",
      "Heartwood Forest travel lands at (0, 500) facing into the clearing, and the walk to Heartwood Grove / signpost is clear and discoverable.",
      "First Grove inspection grants Heartwood Bloom + bundle and writes the Journal entry; repeat inspections show a gentle toast without duplicates; discovery survives rejoin.",
      "Woodcutter's Axe appears in the satchel for both new and existing saves, renders in hand when selected, and gates choppable-tree prompts with expected yields/respawn.",
      "Wild Material Caches look distinct, gather with proximity + cooldown, grant weighted materials (x10 as admin), and respawn without console errors.",
      "Carpentry shows coin fee + owned/needed materials, disables or clearly flags missing crafts, updates counts immediately after crafting, and deducts materials/coins exactly once.",
      "New furniture (Pine Bed, Pantry Cupboard, Framed Cove Painting, Pine Dining Table) crafts, places, persists, and looks right in yard and house; Sell All protects craft materials.",
      "Indoor build works on Tent, Cabin, and Cottage floors: interior grid is visible and aligned, ghost snaps to floor, cells cannot straddle wall/yard, and move mode crosses yard <-> interior without duplicating or losing pieces.",
      "Cove Bike mounts near the farm, rides smoothly with boosted speed/jump, parks with E, restores prior stats, and cleans up on death, respawn, and leave.",
      "Admin unlock tops materials to 9,999+ without inventory spam; coin/materials stay full while admin is active; passcode never appears outside AdminService.",
      "New pictograms and materials/crafting UI render clearly on Phone, Travel, Satchel, Journal, and Guide at desktop and mobile widths, with no letter-glyph fallbacks or overlapping labels."
    ]
  }
};

/* Lane allocation mirrors WorldLayout.shelterLanePosition + ShelterService:
 * lane 0..11 map to the 3x4 lot grid; drawn as individual clickable lot cells. */
function makeLots() {
  var lots = [];
  var cols = 3;
  var rows = 4;
  var baseX = 250;
  var startZ = -142;
  var spacing = 142;
  var half = 68; // 142 - 6 stud gutter between cells
  for (var lane = 0; lane < cols * rows; lane++) {
    var column = lane % cols;
    var row = Math.floor(lane / cols);
    var centredRow = (row + 1) % rows;
    var cx = baseX + column * spacing;
    var cz = startZ + centredRow * spacing;
    lots.push({
      id: "lot-" + lane,
      name: "Homestead Lot " + (lane + 1),
      layer: "districts",
      kind: "lot",
      shape: "rect",
      rect: { minX: cx - half, maxX: cx + half, minZ: cz - half, maxZ: cz + half },
      status: "live",
      fill: "#f6efdc",
      stroke: "#a99a7a",
      label: { text: "LOT " + (lane + 1), sub: "lane " + lane + " · (" + cx + ", " + cz + ")", size: "sm" },
      summary: "Homestead lot " + (lane + 1) + " at (" + cx + ", " + cz + "); allocated as lane index " + lane + ".",
      details: [
        "Spacing 142 studs; lot center (" + cx + ", " + cz + "), allocation lane " + lane + " (0-based).",
        "Each lot builds a canvas tent (Tier 1), pine cabin (Tier 2), or sea-view cottage (Tier 3) on its pad.",
        "Yard furniture sits on the pad grid; the expansion adds indoor cells inside the house floor at InteriorFloorY."
      ]
    });
  }
  return lots;
}
