export const header = `// Expected values are proj4js 2.22.0's, from EPSG:4326 (forward) and to it (inverse); None where it throws or
// returns nothing or a non-finite coordinate. The slots are npm/src/projstring.ts's parse of each PROJ string.

///|
fn check(
  def : String,
  slots : Array[Double],
  forward~ : Array[((Double, Double), (Double, Double)?)],
  inverse~ : Array[((Double, Double), (Double, Double)?)],
) -> Unit raise {
  let wgs = epsg(4326)
  guard @proj.Definition::decode(slots) is Some(d) &&
    @proj.Crs::new(d) is Some(crs) else {
    fail(def)
  }
  let wrong : Array[String] = []
  let show = (p : (Double, Double)?) => {
    match p {
      Some((x, y)) => "(\\{x}, \\{y})"
      None => "None"
    }
  }
  let agree = (got : (Double, Double)?, expected : (Double, Double)?, tol) => {
    match (got, expected) {
      (Some(a), Some(b)) => near(a, b, tol)
      (None, None) => true
      _ => false
    }
  }
  for c in forward {
    let (p, expected) = c
    let got = @proj.transform(wgs, crs, p.0, p.1)
    let tol = if crs.is_geographic() { 1.0e-9 } else { 1.0e-6 }
    if !agree(got, expected, tol) {
      wrong.push("forward \\{show(Some(p))}: \\{show(got)}, not \\{show(expected)}")
    }
  }
  for c in inverse {
    let (p, expected) = c
    let got = @proj.transform(crs, wgs, p.0, p.1)
    if !agree(got, expected, 1.0e-9) {
      wrong.push("inverse \\{show(Some(p))}: \\{show(got)}, not \\{show(expected)}")
    }
  }
  assert_true(wrong.is_empty(), msg="\\{def}: " + wrong.join("; "))
}
`;

const W = "+datum=WGS84";
const R = "+R=6371000";
const E = "+a=6378137 +rf=20";
export const tests = [
  {
    file: "cylindrical",
    name: "Mercator: the equator, the antimeridian and no pole, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=merc +lon_0=0 +x_0=0 +y_0=0 ${W}`, fwd: [[0, 0], [180, 0], [-180, 0], [0, 90], [0, -90], [0, 89.99999], [0, -89.99999], [10, -45]], inv: [[0, 0], [20037508.342789244, 0], [-3000000, -30000000], [0, 1e9]] },
      { def: `+proj=merc +lon_0=0 +x_0=0 +y_0=0 ${R}`, fwd: [[0, 0], [180, 0], [0, 90], [0, -90], [10, -45]], inv: [[0, 0], [1000000, -3000000]] },
      { def: `+proj=merc +lat_ts=35 +lon_0=135 +x_0=1000 +y_0=-2000 ${R}`, fwd: [[135, 0], [-45, 10], [-44.9, 10], [-45.1, 10], [0, -60]], inv: [[1000, -2000], [5000000, 3000000]] },
      { def: `+proj=merc +lat_ts=-35 +lon_0=135 +x_0=1000 +y_0=-2000 ${W}`, fwd: [[135, 0], [0, -60]], inv: [[1000, -2000], [5000000, 3000000]] },
      { def: `+proj=merc +k=0.9 +lon_0=-100 +x_0=0 +y_0=0 ${W}`, fwd: [[-100, 0], [100, 40]], inv: [[2000000, 2000000]] },
    ],
  },
  {
    file: "cylindrical",
    name: "transverse Mercator and UTM: the central meridian, both hemispheres, the pole and beyond the series",
    cases: [
      { def: `+proj=utm +zone=54 ${W}`, fwd: [[141, 0], [141, 35], [141, -35], [138, 0], [144, 84], [141, 90], [141, -90], [-129, 10], [51, 0], [231, 0]], inv: [[500000, 0], [500000, 9997964.943], [200000, -1000000], [500000, 2e7], [9e7, 0]] },
      { def: `+proj=utm +zone=54 +south ${W}`, fwd: [[141, 0], [141, -35], [141, 35], [141, -90]], inv: [[500000, 10000000], [500000, 0], [300000, 12000000]] },
      { def: `+proj=utm +zone=1 ${W}`, fwd: [[-177, 0], [180, 10], [-180, 10], [177, 10]], inv: [[500000, 0]] },
      { def: `+proj=utm +zone=60 ${W}`, fwd: [[177, 0], [180, 10], [-180, 10], [-177, 10]], inv: [[833978.556919, 1106627.763427]] },
      { def: `+proj=tmerc +lat_0=36 +lon_0=139.833333333333 +x_0=100 +y_0=-200 ${W}`, fwd: [[139.833333333333, 36], [139.833333333333, 0], [139.833333333333, -36], [-40.166666666667, 36], [100, 36]], inv: [[100, -200], [100, 0]] },
    ],
  },
  {
    file: "cylindrical",
    name: "UTM takes its zone from lon_0 when no zone is given",
    cases: [
      { def: `+proj=utm +lon_0=141 ${W}`, fwd: [[141, 35], [140, 0]], inv: [[500000, 0]] },
      { def: `+proj=utm +lon_0=-177.5 ${W}`, fwd: [[-177, 35]], inv: [[500000, 0]] },
      { def: `+proj=utm +lon_0=-180 ${W}`, fwd: [[-177, 35]], inv: [[500000, 0]] },
      { def: `+proj=utm +lon_0=179.5 ${W}`, fwd: [[177, 35]], inv: [[500000, 0]] },
      { def: `+proj=utm +lon_0=6 +south ${W}`, fwd: [[9, -35]], inv: [[500000, 10000000]] },
    ],
  },
  {
    file: "conic",
    name: "Lambert conformal conic: the near pole is its apex and just short of the far pole is out of reach, in either hemisphere",
    cases: [
      { def: `+proj=lcc +lat_0=46.5 +lon_0=3 +lat_1=49 +lat_2=44 +x_0=700000 +y_0=6600000 ${W}`, fwd: [[3, 46.5], [3, 90], [50, 90], [3, -90], [-177, 46.5], [183, 46.5], [3, 0], [3, -89.99999], [3, 89.9999999957], [3, -89.9999999957]], inv: [[700000, 6600000], { ll: [3, 90] }, [700000, 2e7], [-5e7, 0]] },
      { def: `+proj=lcc +lat_0=-45 +lon_0=20 +lat_1=-30 +lat_2=-60 +x_0=0 +y_0=0 ${W}`, fwd: [[20, -45], [20, -90], [20, 90], [100, 10], [20, 89.9999999957], [20, -89.9999999957]], inv: [[0, 0], { ll: [20, -90] }, [100000, -9000000]] },
      { def: `+proj=lcc +lat_0=0 +lon_0=0 +lat_1=30 +lat_2=-30 +x_0=0 +y_0=0 ${W}`, fwd: [[10, 10]], inv: [[100000, 100000]] },
      { def: `+proj=lcc +lat_1=46.8 +lat_0=46.8 +lon_0=2 +k_0=0.99987742 +x_0=600000 +y_0=2200000 ${W}`, fwd: [[2, 46.8], [2, 90], [0, 40]], inv: [[600000, 2200000]] },
      { def: `+proj=lcc +lat_0=90 +lon_0=0 +lat_1=70 +lat_2=50 +x_0=0 +y_0=0 ${W}`, fwd: [[0, 90], [30, 60]], inv: [[0, 0], [1000000, -2000000]] },
      { def: `+proj=lcc +lat_0=35 +lon_0=135 +lat_1=30 +lat_2=40 +x_0=0 +y_0=0 ${R}`, fwd: [[135, 35], [135, 90], [135, -90], [100, 10]], inv: [[0, 0], [1000000, 2000000]] },
    ],
  },
  {
    file: "conic",
    name: "Albers equal area: sphere and ellipsoid, one parallel or two, a cone open to the south, and the poles",
    cases: [
      { def: `+proj=aea +lat_0=23 +lon_0=-96 +lat_1=29.5 +lat_2=45.5 +x_0=0 +y_0=0 ${R}`, fwd: [[-96, 23], [-96, 90], [-96, -90], [84, 23], [-120, 40]], inv: [[0, 0], [1000000, 2000000], { ll: [-96, 90] }] },
      { def: `+proj=aea +lat_0=23 +lon_0=-96 +lat_1=29.5 +lat_2=45.5 +x_0=1000 +y_0=2000 ${W}`, fwd: [[-96, 23], [-96, 90], [-96, -90], [84, 23], [-120, 40]], inv: [[1000, 2000], [1000000, 2000000], { ll: [-96, 90] }] },
      { def: `+proj=aea +lat_0=0 +lon_0=132 +lat_1=-18 +lat_2=-36 +x_0=0 +y_0=0 ${W}`, fwd: [[132, 0], [132, -90], [132, 90], [150, -30]], inv: [[0, 0], [1000000, -3000000]] },
      { def: `+proj=aea +lat_0=0 +lon_0=132 +lat_1=-18 +lat_2=-36 +x_0=0 +y_0=0 ${R}`, fwd: [[132, 0], [150, -30]], inv: [[0, 0], [1000000, -3000000]] },
      { def: `+proj=aea +lat_0=40 +lon_0=0 +lat_1=40 +x_0=0 +y_0=0 ${W}`, fwd: [[0, 40], [10, 50]], inv: [[0, 0], [500000, 500000]] },
    ],
  },
  {
    file: "conic",
    name: "equidistant conic: sphere and ellipsoid, one parallel or two, a cone open to the south, the poles, and a latitude folded past one",
    cases: [
      { def: `+proj=eqdc +lat_0=40 +lon_0=-96 +lat_1=20 +lat_2=60 +x_0=1000 +y_0=2000 ${W}`, fwd: [[-96, 40], [-96, 90], [-96, -90], [84, 40], [-120, 30]], inv: [[1000, 2000], [1000000, 2000000], { ll: [-96, 90] }] },
      { def: `+proj=eqdc +lat_0=40 +lon_0=-96 +lat_1=20 +lat_2=60 +x_0=1000 +y_0=2000 ${R}`, fwd: [[-96, 40], [-96, 90], [-96, -90], [-120, 30]], inv: [[1000, 2000], [1000000, 2000000], [1000, 2e7], [1000, 6500000]] },
      { def: `+proj=eqdc +lat_0=-40 +lon_0=20 +lat_1=-20 +lat_2=-60 +x_0=0 +y_0=0 ${W}`, fwd: [[20, -40], [20, -90], [40, -30]], inv: [[0, 0], [1000000, -2000000]] },
      { def: `+proj=eqdc +lat_0=-40 +lon_0=20 +lat_1=-20 +lat_2=-60 +x_0=0 +y_0=0 ${R}`, fwd: [[20, -40], [40, -30]], inv: [[0, 0], [1000000, -2000000]] },
      { def: `+proj=eqdc +lat_0=40 +lon_0=0 +lat_1=40 +x_0=0 +y_0=0 ${W}`, fwd: [[0, 40], [10, 50]], inv: [[0, 0], [500000, 500000]] },
    ],
  },
  {
    file: "conic",
    name: "Bonne: the standard parallel, the poles and the far side, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=bonne +lat_1=45 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, 45], [10, 90], [10, -90], [-170, 45], [100, 0], [40, 89.99999]], inv: [[1000, 2000], { ll: [10, 90] }, { ll: [10, -90] }, [1000, 3e7], [3e7, 2000]] },
      { def: `+proj=bonne +lat_1=45 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, 45], [10, 90], [10, -90], [-170, 45], [100, 0]], inv: [[1000, 2000], { ll: [10, 90] }, { ll: [10, -90] }, [1000, 3e7], [3e7, 2000]] },
      { def: `+proj=bonne +lat_1=-30 +lon_0=0 +x_0=0 +y_0=0 ${R}`, fwd: [[0, -30], [20, 10]], inv: [[0, 0], [1000000, 1000000]] },
      { def: `+proj=bonne +lat_1=90 +lon_0=0 +x_0=0 +y_0=0 ${R}`, fwd: [[0, 90], [20, 10], [90, 0]], inv: [[0, 0], [1000000, -1000000]] },
      { def: `+proj=bonne +lat_1=89.999999999 +lon_0=0 +x_0=0 +y_0=0 ${R}`, fwd: [[20, 10]], inv: [[1000000, -1000000]] },
    ],
  },
  {
    file: "conic",
    name: "polyconic: the equator is a straight line, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=poly +lat_0=30 +lon_0=-54 +x_0=5000000 +y_0=10000000 ${W}`, fwd: [[-54, 30], [-54, 0], [-50, 0], [-50, 1e-9], [-60, -20], [-54, 90], [-50, 45]], inv: [[5000000, 10000000], { ll: [-50, 0] }, { ll: [-60, -20] }, { ll: [-50, 45] }] },
      { def: `+proj=poly +lat_0=30 +lon_0=-54 +x_0=5000000 +y_0=10000000 ${R}`, fwd: [[-54, 30], [-54, 0], [-50, 0], [-60, -20], [-50, 45], [-54, 100]], inv: [[5000000, 10000000], { ll: [-50, 0] }, { ll: [-60, -20] }, { ll: [-50, 45] }] },
    ],
  },
  {
    file: "azimuthal",
    name: "azimuthal equidistant: polar and oblique, sphere and ellipsoid, the center and beyond the antipode",
    cases: [
      { def: `+proj=aeqd +lat_0=90 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, 90], [10, 0], [100, 45], [-170, -30], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [1000, 2.1e7], [-4000000, 5000000]] },
      { def: `+proj=aeqd +lat_0=-90 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, -90], [10, 0], [100, 45], [-170, -30], [10, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [-4000000, 5000000]] },
      { def: `+proj=aeqd +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 ${R}`, fwd: [[135, 35], [-45, -35], [135, 90], [0, 0]], inv: [[1000, 2000], [1001000, 2000], [1000, 2.1e7], [-4000000, 5000000]] },
      { def: `+proj=aeqd +lat_0=90 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, 90], [10, 0], [100, 45], [-170, -30], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [-4000000, 5000000]] },
      { def: `+proj=aeqd +lat_0=-90 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, -90], [10, 0], [100, 45], [-170, -30], [10, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [-4000000, 5000000]] },
      { def: `+proj=aeqd +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 ${W}`, fwd: [[135, 35], [135, 90], [0, 0], [136, 35]], inv: [[1000, 2000], [1001000, 2000], [-4000000, 5000000]] },
      { def: `+proj=aeqd +lat_0=35 +lon_0=0 +x_0=1000 +y_0=2000 ${W}`, fwd: [[0, 35], [1e-11, 35], [0, 35.0000001]], inv: [] },
    ],
  },
  {
    file: "azimuthal",
    name: "Lambert azimuthal equal area: polar, equatorial and oblique, sphere and ellipsoid, the center and its antipode",
    cases: [
      { def: `+proj=laea +lat_0=90 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, 90], [10, 0], [100, 45], [-170, -30], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [1000, 1.4e7]] },
      { def: `+proj=laea +lat_0=-90 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, -90], [10, 0], [100, 45], [-170, -30], [10, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [1000, 1.4e7]] },
      { def: `+proj=laea +lat_0=0 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, 0], [-170, 0], [100, 45], [10, 90], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [1000, 1.4e7]] },
      { def: `+proj=laea +lat_0=45 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, 45], [-170, -45], [100, 45], [10, 90], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [1000, 1.4e7]] },
      { def: `+proj=laea +lat_0=90 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, 90], [10, 0], [100, 45], [-170, -30], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=laea +lat_0=-90 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, -90], [10, 0], [100, 45], [-170, -30], [10, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=laea +lat_0=0 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, 0], [-170, 0], [100, 45], [10, 90], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=laea +lat_0=45 +lon_0=10 +x_0=1000 +y_0=2000 ${W}`, fwd: [[10, 45], [-170, -45], [100, 45], [10, 90], [10, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
    ],
  },
  {
    file: "azimuthal",
    name: "orthographic: the near side only, its edge, the center and the polar aspects",
    cases: [
      { def: `+proj=ortho +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 ${R}`, fwd: [[135, 35], [135, -55], [135, -55.001], [-45, -35], [225, 0], [45, 0], [44.9, 0]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [1000, 6373000], [1000, 7000000]] },
      { def: `+proj=ortho +lat_0=90 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, 90], [10, 0], [100, 45], [10, -1]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [-4000000, 3000000]] },
      { def: `+proj=ortho +lat_0=-90 +lon_0=10 +x_0=1000 +y_0=2000 ${R}`, fwd: [[10, -90], [10, 0], [100, -45], [10, 1]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000], [-4000000, 3000000]] },
    ],
  },
  {
    file: "azimuthal",
    name: "gnomonic: the near hemisphere, and a point behind it placed far away",
    cases: [
      { def: `+proj=gnom +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 ${R}`, fwd: [[135, 35], [100, 10], [135, 90], [170, -20], [-40, -30], [-45, -35], [45, 0]], inv: [[1001000, 2000], [1000, -3000000], [-9000000, 8000000]] },
      { def: `+proj=gnom +lat_0=90 +lon_0=0 +x_0=0 +y_0=0 ${R}`, fwd: [[0, 90], [45, 45]], inv: [[1000000, -1000000]] },
    ],
  },
  {
    file: "azimuthal",
    name: "stereographic: polar with a true-scale latitude, equatorial and oblique, sphere and ellipsoid, the center and its antipode",
    cases: [
      { def: `+proj=stere +lat_0=90 +lat_ts=70 +lon_0=-45 +x_0=1000 +y_0=2000 ${R}`, fwd: [[-45, 90], [-45, 0], [45, 60], [135, -30], [-45, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=stere +lat_0=-90 +lat_ts=-71 +lon_0=20 +x_0=1000 +y_0=2000 ${R}`, fwd: [[20, -90], [20, 0], [110, -60], [20, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=stere +lat_0=90 +lon_0=-45 +k=0.994 +x_0=0 +y_0=0 ${R}`, fwd: [[45, 60]], inv: [[1001000, 2000]] },
      { def: `+proj=stere +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 ${R}`, fwd: [[135, 35], [-45, -35], [100, 10], [135, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=stere +lat_0=90 +lat_ts=70 +lon_0=-45 +x_0=1000 +y_0=2000 ${W}`, fwd: [[-45, 90], [-45, 0], [45, 60], [135, -30], [-45, -90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=stere +lat_0=-90 +lat_ts=-71 +lon_0=20 +x_0=1000 +y_0=2000 ${W}`, fwd: [[20, -90], [20, 0], [110, -60], [20, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=stere +lat_0=90 +lon_0=0 +k=0.994 +x_0=0 +y_0=0 ${W}`, fwd: [[45, 60], [0, 90]], inv: [[1001000, 2000]] },
      { def: `+proj=stere +lat_0=90 +lat_ts=90 +lon_0=0 +x_0=0 +y_0=0 ${W}`, fwd: [[45, 60]], inv: [[1001000, 2000]] },
      { def: `+proj=stere +lat_0=0 +lon_0=135 +x_0=1000 +y_0=0 +k=0.9996 ${W}`, fwd: [[135, 0], [-45, 0], [100, 10], [150, -40], [135, 90]], inv: [[1000, 0], [1001000, 2000], [1000, -3000000]] },
      { def: `+proj=stere +lat_0=35 +lon_0=135 +x_0=1000 +y_0=2000 ${W}`, fwd: [[135, 35], [-45, -35], [100, 10], [135, 90]], inv: [[1000, 2000], [1001000, 2000], [1000, -3000000]] },
    ],
  },
  {
    file: "azimuthal",
    name: "oblique stereographic on the Gaussian sphere: its center both ways",
    cases: [
      { def: `+proj=sterea +lat_0=52.1561605555556 +lon_0=5.38763888888889 +k=0.9999079 +x_0=155000 +y_0=463000 +ellps=bessel`, fwd: [[5.38763888888889, 52.1561605555556], [6, 53], [-174.6, -52]], inv: [[155000, 463000], [156000, 463000], [155000, 300000]] },
    ],
  },
  {
    file: "cylindrical",
    name: "Cassini: the central meridian, the equator and a pole, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=cass +lat_0=52.4186482777778 +lon_0=13.6272036666667 +x_0=40000 +y_0=10000 +ellps=bessel`, fwd: [[13.6272036666667, 52.4186482777778], [13.6272036666667, 90], [13.6272036666667, 0], [14, -52], [13, 53], [33.6, 40], [-10, -60]], inv: [[40000, 10000], { ll: [13.6272036666667, 90] }, { ll: [13.6272036666667, -90] }, [45000, -1000000], [30000, 20000], [1500000, 500000], [-1200000, -3000000]] },
      { def: `+proj=cass +lat_0=35 +lon_0=135 +x_0=40000 +y_0=10000 ${R}`, fwd: [[135, 35], [135, 0], [140, -30], [225, 0]], inv: [[40000, 10000], [45000, -1000000], [40000, 7000000]] },
    ],
  },
  {
    file: "cylindrical",
    name: "equidistant cylindrical: a true-scale latitude, the antimeridian and latitudes folded past a pole",
    cases: [
      { def: `+proj=eqc +lat_ts=30 +lat_0=10 +lon_0=20 +x_0=1000 +y_0=2000 ${W}`, fwd: [[20, 10], [200, 10], [-160, 10], [20, 90], [20, -90], [20, -85], [50, 40]], inv: [[1000, 2000], [1001000, 2000], [1000, -9000000], [1000, 9500000], [2.2e7, 2000]] },
      { def: `+proj=eqc +x_0=0 +y_0=0 ${R}`, fwd: [[180, 90], [-180, -90], [0, 0]], inv: [[0, 0], [1000000, 1000000]] },
    ],
  },
  {
    file: "cylindrical",
    name: "cylindrical equal area: a true-scale latitude and the poles, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=cea +lat_ts=30 +lon_0=20 +x_0=1000 +y_0=2000 ${W}`, fwd: [[20, 0], [20, 90], [20, -90], [200, 10], [50, -40]], inv: [[1000, 2000], { ll: [20, 90] }, { ll: [20, -90] }, [1001000, -3000000], [1000, 8000000]] },
      { def: `+proj=cea +lat_ts=30 +lon_0=20 +x_0=1000 +y_0=2000 ${R}`, fwd: [[20, 0], [20, 90], [20, -90], [200, 10], [50, -40]], inv: [[1000, 2000], [1001000, -3000000], [1000, 8000000]] },
      { def: `+proj=cea +lat_ts=0 +lon_0=0 +x_0=0 +y_0=0 ${R}`, fwd: [[50, -40]], inv: [[1001000, -3000000]] },
    ],
  },
  {
    file: "cylindrical",
    name: "Miller: the poles are finite, and false origins come off on the way back",
    cases: [
      { def: `+proj=mill +lon_0=20 +x_0=1000 +y_0=2000 ${R}`, fwd: [[20, 0], [20, 90], [20, -90], [200, 10], [50, -40]], inv: [[1000, 2000], [1001000, -3000000]] },
    ],
  },
  {
    file: "flat",
    name: "an ellipsoid of flattening 1/20 brings out the higher terms of each series",
    cases: [
      { def: `+proj=tmerc +lat_0=10 +lon_0=20 +k=0.9996 +x_0=500000 +y_0=0 ${E}`, fwd: [[20, 10], [35, 50], [-10, -70], [60, 5], [20, 89]], inv: [[500000, 0], [1500000, 4000000], [-2000000, -7000000]] },
      { def: `+proj=utm +zone=33 +south ${E}`, fwd: [[15, -30], [18, 60]], inv: [[700000, 6000000]] },
      { def: `+proj=merc +lat_ts=40 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 5000000], [1000, -9000000]] },
      { def: `+proj=lcc +lat_0=40 +lon_0=0 +lat_1=30 +lat_2=60 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50], [0, 90]], inv: [[2000000, 3000000], [1000, -9000000]] },
      { def: `+proj=aea +lat_0=40 +lon_0=0 +lat_1=30 +lat_2=60 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50], [0, 90]], inv: [[2000000, 3000000], [1000, -5000000]] },
      { def: `+proj=eqdc +lat_0=40 +lon_0=0 +lat_1=30 +lat_2=60 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50], [0, 90]], inv: [[2000000, 3000000], [1000, -5000000]] },
      { def: `+proj=bonne +lat_1=40 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000], [1000, -5000000]] },
      { def: `+proj=poly +lat_0=40 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000], [1000, -5000000]] },
      { def: `+proj=cass +lat_0=40 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[10, 70], [-10, -50]], inv: [[500000, 3000000], [1000, -5000000]] },
      { def: `+proj=aeqd +lat_0=90 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=aeqd +lat_0=-90 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=aeqd +lat_0=40 +lon_0=10 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50], [150, 20]], inv: [[2000000, 3000000], [-9000000, -8000000]] },
      { def: `+proj=laea +lat_0=90 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=laea +lat_0=-90 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=laea +lat_0=0 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=laea +lat_0=40 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=stere +lat_0=90 +lat_ts=70 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=stere +lat_0=-90 +lon_0=0 +k=0.994 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=stere +lat_0=40 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=stere +lat_0=0 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=sterea +lat_0=40 +lon_0=0 +k=0.9999 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=sinu +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=cea +lat_ts=30 +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=eqearth +lon_0=0 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=omerc +lat_0=40 +lonc=10 +alpha=30 +k=0.9996 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=omerc +lat_0=40 +lon_1=0 +lat_1=30 +lon_2=20 +lat_2=50 +k=1 +x_0=0 +y_0=0 ${E}`, fwd: [[30, 70], [-30, -50]], inv: [[2000000, 3000000]] },
      { def: `+proj=somerc +lat_0=46.9524055555556 +lon_0=7.43958333333333 +k_0=1 +x_0=0 +y_0=0 ${E}`, fwd: [[10, 60], [5, 30]], inv: [[200000, 300000]] },
    ],
  },
  {
    name: "sinusoidal and Eckert VI: the poles are points, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=sinu +lon_0=20 +x_0=0 +y_0=0 ${W}`, fwd: [[20, 0], [20, 90], [100, 90], [20, -90], [200, 10], [50, -40]], inv: [[0, 0], { ll: [20, 90] }, { ll: [20, -90] }, [1000000, -3000000], [0, 10001965.7293]] },
      { def: `+proj=sinu +lon_0=20 +x_0=0 +y_0=0 ${R}`, fwd: [[20, 0], [20, 90], [100, 90], [20, -90], [200, 10], [50, -40]], inv: [[0, 0], [1000000, -3000000], [0, 10007543.398010286], [0, 1.1e7]] },
      { def: `+proj=eck6 +lon_0=20 +x_0=0 +y_0=0 ${R}`, fwd: [[20, 0], [20, 90], [100, 90], [20, -90], [200, 10], [50, -40]], inv: [[0, 0], [1000000, -3000000], { ll: [100, 90] }, [0, 1.1e7]] },
      { def: `+proj=eck6 +lon_0=20 +x_0=0 +y_0=0 ${W}`, fwd: [[50, -40]], inv: [[1000000, -3000000]] },
    ],
  },
  {
    name: "Mollweide: the poles are points, and points beyond the ellipse are pulled onto it",
    cases: [
      { def: `+proj=moll +lon_0=20 +x_0=1000 +y_0=2000 ${R}`, fwd: [[20, 0], [20, 90], [100, 90], [100, -90], [200, 10], [50, -40], [100, 89.999999999]], inv: [[1000, 2000], [1001000, -3000000], [1000, 9.1e6], [1000, -9.1e6], [1.9e7, 2000], [-1.9e7, 2000]] },
    ],
  },
  {
    name: "Robinson: within a 5° band and on its edge, the last band, the poles and beyond",
    cases: [
      { def: `+proj=robin +lon_0=20 +x_0=1000 +y_0=2000 ${R}`, fwd: [[20, 0], [50, 2.5], [50, 5], [50, -5], [50, 37], [50, -62], [50, 84.9], [50, 85], [50, 87], [50, 90], [50, -90], [200, 10]], inv: [[1000, 2000], [1001000, 100000], [1001000, -100000], { ll: [50, 5] }, { ll: [50, 37] }, { ll: [50, -62] }, { ll: [50, 87] }, { ll: [50, 90] }, { ll: [50, -90] }, [1001000, 9e6], [1001000, -9e6]] },
    ],
  },
  {
    name: "Equal Earth: the equator and the poles, on the ellipsoid and the sphere",
    cases: [
      { def: `+proj=eqearth +lon_0=20 +x_0=1000 +y_0=2000 ${W}`, fwd: [[20, 0], [20, 90], [100, -90], [200, 10], [50, -40]], inv: [[1000, 2000], [1001000, -3000000], { ll: [100, 90] }] },
      { def: `+proj=eqearth +lon_0=20 +x_0=1000 +y_0=2000 ${R}`, fwd: [[20, 0], [20, 90], [100, -90], [200, 10], [50, -40]], inv: [[1000, 2000], [1001000, -3000000], { ll: [100, 90] }] },
    ],
  },
  {
    name: "oblique Mercator: by azimuth, by rotation, by two points, unrotated, from the natural origin, south of the equator, and the poles",
    cases: [
      { def: `+proj=omerc +lat_0=4 +lonc=115 +alpha=53.3158204722222 +gamma=53.1301023611111 +k=0.99984 +x_0=590476.87 +y_0=442857.65 ${W}`, fwd: [[115, 4], [115, 90], [115, -90], [110, 0], [-65, -4]], inv: [[590476.87, 442857.65], [600000, 500000]] },
      { def: `+proj=omerc +lat_0=4 +lonc=115 +alpha=53.3158204722222 +k=0.99984 +x_0=590476.87 +y_0=442857.65 +no_uoff ${W}`, fwd: [[115, 4], [110, 0]], inv: [[590476.87, 442857.65]] },
      { def: `+proj=omerc +lat_0=-18 +lonc=46 +alpha=30 +k=0.9995 +x_0=400000 +y_0=800000 ${W}`, fwd: [[46, -18], [50, -20], [46, 90]], inv: [[400000, 800000]] },
      { def: `+proj=omerc +lat_0=0 +lonc=10 +alpha=45 +x_0=0 +y_0=0 ${W}`, fwd: [[10, 0], [15, 5]], inv: [[0, 0], [100000, 200000]] },
      { def: `+proj=omerc +lat_0=40 +lon_1=-120 +lat_1=35 +lon_2=-100 +lat_2=45 +k=1 +x_0=0 +y_0=0 ${W}`, fwd: [[-110, 40], [-120, 35]], inv: [[0, 0]] },
      { def: `+proj=omerc +lat_0=40 +lon_1=170 +lat_1=35 +lon_2=-170 +lat_2=45 +k=1 +x_0=0 +y_0=0 ${W}`, fwd: [[180, 40]], inv: [[0, 0]] },
      { def: `+proj=omerc +lat_0=40 +lon_1=-170 +lat_1=35 +lon_2=170 +lat_2=45 +k=1 +x_0=0 +y_0=0 ${W}`, fwd: [[180, 40]], inv: [[0, 0]] },
    ],
  },
  {
    name: "Swiss oblique Mercator: its center both ways and a point far from it",
    cases: [
      { def: `+proj=somerc +lat_0=46.9524055555556 +lon_0=7.43958333333333 +k_0=1 +x_0=2600000 +y_0=1200000 +ellps=bessel`, fwd: [[7.43958333333333, 46.9524055555556], [10, 45], [7.43958333333333, 90], [-100, -30]], inv: [[2600000, 1200000], [2700000, 1100000], [2600000, 9e7]] },
    ],
  },
  {
    name: "Krovak: its default center, either axis order, and a point far from it",
    cases: [
      { def: `+proj=krovak +ellps=bessel`, fwd: [[14.4, 50.1], [24.8333333333333, 49.5]], inv: [[-743000, -1043000]] },
      { def: `+proj=krovak +lat_0=49.5 +lon_0=24.8333333333333 +k=0.9999 +ellps=bessel +czech`, fwd: [[14.4, 50.1], [24.8333333333333, 49.5], [-60, -40]], inv: [[743000, 1043000]] },
    ],
  },
  {
    name: "geographic CRSs: a prime meridian, a longitude wrap and a datum's own ellipsoid",
    cases: [
      { def: `+proj=longlat +pm=paris ${W}`, fwd: [[2.337229166667, 48], [0, 0], [-179, 10]], inv: [[0, 48], [179, -10]] },
      { def: `+proj=longlat +lon_wrap=180 ${W}`, fwd: [[-10, 5], [10, 5], [-180, 0], [180, 0], [0, 0], [359, 0]], inv: [[350, 5], [-10, 5]] },
      { def: `+proj=longlat +lon_wrap=0 ${W}`, fwd: [[190, 5], [-190, 5], [180, 0]], inv: [[190, 5]] },
      { def: `+proj=longlat +ellps=bessel +towgs84=-146.414,507.337,680.507`, fwd: [[139.7671, 35.6812], [0, 90], [0, -90], [180, 0], [-180, 0]], inv: [[139.7671, 35.6812], [0, 90], [200, 10], [10, 91]] },
      { def: `+proj=longlat +ellps=bessel`, fwd: [[139.7671, 35.6812]], inv: [[139.7671, 35.6812]] },
    ],
  },
  {
    name: "units: coordinates in a CRS's own unit, by name or by +to_meter",
    cases: [
      { def: `+proj=utm +zone=54 +units=km ${W}`, fwd: [[141, 35]], inv: [[500, 3873.043]] },
      { def: `+proj=merc +lon_0=0 +to_meter=0.3048 +x_0=0 +y_0=0 ${W}`, fwd: [[10, 20]], inv: [[1000000, 2000000]] },
      { def: `+proj=merc +lon_0=0 +units=unknown +x_0=0 +y_0=0 ${W}`, fwd: [[10, 20]], inv: [[1000000, 2000000]] },
    ],
  },
];
