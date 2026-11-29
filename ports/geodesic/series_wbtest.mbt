// Expected values computed with geographiclib-geodesic 2.2.0's series and the coefficients of its Geodesic objects
// (MIT License, Copyright (c) Charles Karney).

///|
test "the A1 and A2 scale factors evaluate as the library's" {
  expect_same("a1m1f(0.1)", a1m1f(0.1), 0.11389062934027779)
  expect_same("a2m1f(0.1)", a2m1f(0.1), -0.0977372549715909)
  expect_same("a1m1f(-0.07)", a1m1f(-0.07), -0.06427534989176037)
  expect_same("a2m1f(-0.07)", a2m1f(-0.07), 0.07131437510862317)
  expect_same(
    "a1m1f(0.0016792203863837047)",
    a1m1f(0.0016792203863837047),
    0.0016827510416387817,
  )
  expect_same(
    "a2m1f(0.0016792203863837047)",
    a2m1f(0.0016792203863837047),
    -0.0016785166237494153,
  )
}

///|
test "the C1, C1' and C2 Fourier coefficients evaluate as the library's" {
  let c = FixedArray::make(7, 0.0)
  fourier(c1f_coeff, 0.1, c)
  expect_array("c1f_coeff at 0.1", c, [
    0.0, -0.0498128125, -0.0006218793945312501, -0.000020716145833333337, -9.707031250000003e-7,
    -5.4687500000000026e-8, -3.417968750000001e-9,
  ])
  let c = FixedArray::make(7, 0.0)
  fourier(c1pf_coeff, 0.1, c)
  expect_array("c1pf_coeff at 0.1", c, [
    0.0, 0.04972008463541667, 0.003086784261067709, 0.0002962239583333334, 0.00003415716145833334,
    0.000004514322916666668, 6.198079427083336e-7,
  ])
  let c = FixedArray::make(7, 0.0)
  fourier(c2f_coeff, 0.1, c)
  expect_array("c2f_coeff at 0.1", c, [
    0.0, 0.0500628125, 0.0018781420898437505, 0.0001043619791666667, 0.000006849609375000002,
    4.921875000000002e-7, 3.7597656250000014e-8,
  ])
  let c = FixedArray::make(7, 0.0)
  fourier(c1f_coeff, -0.07, c)
  expect_array("c1f_coeff at -0.07", c, [
    0.0, 0.034935740021875, -0.0003055002045122071, 0.000007126137630208335, -2.3378330664062507e-7,
    9.191328125000003e-9, -4.0212060546875023e-10,
  ])
  let c = FixedArray::make(7, 0.0)
  fourier(c1pf_coeff, -0.07, c)
  expect_array("c1pf_coeff at -0.07", c, [
    0.0, -0.03490375556217448, 0.001522034490905355, -0.00010262979817708336, 0.000008315501786848962,
    -7.58722252604167e-7, 7.291978465169274e-8,
  ])
  let c = FixedArray::make(7, 0.0)
  fourier(c2f_coeff, -0.07, c)
  expect_array("c2f_coeff at -0.07", c, [
    0.0, -0.035021490021875004, 0.0009195023231030274, -0.00003576199283854168, 0.0000016429170761718758,
    -8.272195312500003e-8, 4.423326660156253e-9,
  ])
}

///|
test "sin_cos_series sums sine and cosine series of even and odd length" {
  expect_same(
    "sine series of 7 at (0.6, 0.8)",
    sin_cos_series(true, 0.6, 0.8, [
      0.0, 0.5714285714285714, -0.3214285714285714, 0.17857142857142858, -0.09821428571428571,
      0.053571428571428575, 0.029017857142857144,
    ]),
    0.38401263074742853,
  )
  expect_same(
    "sine series of 7 at (-0.28, 0.96)",
    sin_cos_series(true, -0.28, 0.96, [
      0.0, 0.5714285714285714, -0.3214285714285714, 0.17857142857142858, -0.09821428571428571,
      0.053571428571428575, 0.029017857142857144,
    ]),
    -0.12611026994371363,
  )
  expect_same(
    "sine series of 7 at (0.8, -0.6)",
    sin_cos_series(true, 0.8, -0.6, [
      0.0, 0.5714285714285714, -0.3214285714285714, 0.17857142857142858, -0.09821428571428571,
      0.053571428571428575, 0.029017857142857144,
    ]),
    -0.4939977079954285,
  )
  expect_same(
    "sine series of 7 at (0, 1)",
    sin_cos_series(true, 0.0, 1.0, [
      0.0, 0.5714285714285714, -0.3214285714285714, 0.17857142857142858, -0.09821428571428571,
      0.053571428571428575, 0.029017857142857144,
    ]),
    0.0,
  )
  expect_same(
    "sine series of 7 at (1, 0)",
    sin_cos_series(true, 1.0, 0.0, [
      0.0, 0.5714285714285714, -0.3214285714285714, 0.17857142857142858, -0.09821428571428571,
      0.053571428571428575, 0.029017857142857144,
    ]),
    0.0,
  )
  expect_same(
    "sine series of 6 at (0.6, 0.8)",
    sin_cos_series(true, 0.6, 0.8, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    -0.13063478476799997,
  )
  expect_same(
    "sine series of 6 at (-0.28, 0.96)",
    sin_cos_series(true, -0.28, 0.96, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    -0.029322031486534384,
  )
  expect_same(
    "sine series of 6 at (0.8, -0.6)",
    sin_cos_series(true, 0.8, -0.6, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.33956764876800005,
  )
  expect_same(
    "sine series of 6 at (0, 1)",
    sin_cos_series(true, 0.0, 1.0, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.0,
  )
  expect_same(
    "sine series of 6 at (1, 0)",
    sin_cos_series(true, 1.0, 0.0, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.0,
  )
  expect_same(
    "cosine series of 6 at (0.6, 0.8)",
    sin_cos_series(false, 0.6, 0.8, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.15619356508159998,
  )
  expect_same(
    "cosine series of 6 at (-0.28, 0.96)",
    sin_cos_series(false, -0.28, 0.96, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.16619771837276445,
  )
  expect_same(
    "cosine series of 6 at (0.8, -0.6)",
    sin_cos_series(false, 0.8, -0.6, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    -0.43667384954880006,
  )
  expect_same(
    "cosine series of 6 at (0, 1)",
    sin_cos_series(false, 0.0, 1.0, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.24999999999999994,
  )
  expect_same(
    "cosine series of 6 at (1, 0)",
    sin_cos_series(false, 1.0, 0.0, [0.3, -0.2, 0.11, 0.07, -0.05, 0.02]),
    0.0,
  )
  expect_same(
    "cosine series of 5 at (0.6, 0.8)",
    sin_cos_series(false, 0.6, 0.8, [0.3, -0.2, 0.11, 0.07, -0.05]),
    0.14219253759999995,
  )
  expect_same(
    "cosine series of 5 at (-0.28, 0.96)",
    sin_cos_series(false, -0.28, 0.96, [0.3, -0.2, 0.11, 0.07, -0.05]),
    0.18619377531821749,
  )
  expect_same(
    "cosine series of 5 at (0.8, -0.6)",
    sin_cos_series(false, 0.8, -0.6, [0.3, -0.2, 0.11, 0.07, -0.05]),
    -0.45095569920000006,
  )
  expect_same(
    "cosine series of 5 at (0, 1)",
    sin_cos_series(false, 0.0, 1.0, [0.3, -0.2, 0.11, 0.07, -0.05]),
    0.23,
  )
  expect_same(
    "cosine series of 5 at (1, 0)",
    sin_cos_series(false, 1.0, 0.0, [0.3, -0.2, 0.11, 0.07, -0.05]),
    0.0,
  )
}

///|
test "new derives the ellipsoid's constants" {
  let g = Geodesic::wgs84()
  expect_same("wgs84 a", g.a, 6378137.0)
  expect_same("wgs84 f", g.f, 0.0033528106647474805)
  expect_same("wgs84 f1", g.f1, 0.9966471893352525)
  expect_same("wgs84 e2", g.e2, 0.0066943799901413165)
  expect_same("wgs84 ep2", g.ep2, 0.006739496742276434)
  expect_same("wgs84 n", g.n, 0.0016792203863837047)
  expect_same("wgs84 b", g.b, 6356752.314245179)
  expect_same("wgs84 etol2", g.etol2, 3.6424611488788524e-8)
  expect_near("wgs84 c2", g.c2, 40589732499314.76, 0.0162358929997259)
  let g = Geodesic::new(6.4e6, 0.1).unwrap()
  expect_same("flat a", g.a, 6400000.0)
  expect_same("flat f", g.f, 0.1)
  expect_same("flat f1", g.f1, 0.9)
  expect_same("flat e2", g.e2, 0.19)
  expect_same("flat ep2", g.ep2, 0.2345679012345679)
  expect_same("flat n", g.n, 0.052631578947368425)
  expect_same("flat b", g.b, 5760000.0)
  expect_same("flat etol2", g.etol2, 6.837121661620194e-9)
  expect_near("flat c2", g.c2, 38258297197155.664, 0.015303318878862266)
  let g = Geodesic::new(6.4e6, -0.006666666666666667).unwrap()
  expect_same("prolate a", g.a, 6400000.0)
  expect_same("prolate f", g.f, -0.006666666666666667)
  expect_same("prolate f1", g.f1, 1.0066666666666666)
  expect_same("prolate e2", g.e2, -0.01337777777777778)
  expect_same("prolate ep2", g.ep2, -0.01320117538704443)
  expect_same("prolate n", g.n, -0.0033222591362126247)
  expect_same("prolate b", g.b, 6442666.666666666)
  expect_same("prolate etol2", g.etol2, 2.5809568279517847e-8)
  expect_near("prolate c2", g.c2, 41142165346863.15, 0.01645686613874526)
  let g = Geodesic::new(6.4e6, 0).unwrap()
  expect_same("sphere a", g.a, 6400000.0)
  expect_same("sphere f", g.f, 0.0)
  expect_same("sphere f1", g.f1, 1.0)
  expect_same("sphere e2", g.e2, 0.0)
  expect_same("sphere ep2", g.ep2, 0.0)
  expect_same("sphere n", g.n, 0.0)
  expect_same("sphere b", g.b, 6400000.0)
  expect_same("sphere etol2", g.etol2, 6.664001874625056e-8)
  expect_near("sphere c2", g.c2, 40960000000000.0, 0.016384)
  let g = Geodesic::new(6.4e6, 0.0005).unwrap()
  expect_same("barely flattened a", g.a, 6400000.0)
  expect_same("barely flattened f", g.f, 0.0005)
  expect_same("barely flattened f1", g.f1, 0.9995)
  expect_same("barely flattened e2", g.e2, 0.00099975)
  expect_same("barely flattened ep2", g.ep2, 0.0010007505003126875)
  expect_same("barely flattened n", g.n, 0.0002500625156289072)
  expect_same("barely flattened b", g.b, 6396800.0)
  expect_same("barely flattened etol2", g.etol2, 6.664835031079475e-8)
  expect_near(
    "barely flattened c2",
    g.c2,
    40946347349528.44,
    0.016378538939811376,
  )
}

///|
test "new expands the A3, C3 and C4 polynomials in the third flattening" {
  let g = Geodesic::wgs84()
  expect_array("wgs84 a3x", g.a3x, [
    -0.0234375, -0.046927475637074494, -0.06281503005876607, -0.2502088451303832,
    -0.49916038980680816, 1.0,
  ])
  expect_array("wgs84 c3x", g.c3x, [
    0.0234375, 0.03908873781853724, 0.04695366939653196, 0.12499964752736174, 0.24958019490340408,
    0.01953125, 0.02345061890926862, 0.046822392185686165, 0.062342661206936094,
    0.013671875, 0.023393770302437927, 0.025963026642854565, 0.013671875, 0.01362595881755982,
    0.008203125,
  ])
  expect_array("wgs84 c4x", g.c4x, [
    0.00646020646020646, 0.0035037627212872787, 0.034742279454780166, -0.01921732223244865,
    -0.19923321555984239, 0.6662190894642603, 0.000111000111000111, 0.003426620602971002,
    -0.009510765372597735, -0.01893413691235592, 0.0221370239510936, 0.0007459207459207459,
    -0.004142006291321442, -0.00504225176309005, 0.007584982177746079, -0.0021565735851450138,
    -0.001962613370670692, 0.0036104265913438913, -0.0009472009472009472, 0.0020416649913317735,
    0.0012916376552740189,
  ])
  let g = Geodesic::new(6.4e6, 0.1).unwrap()
  expect_array("flat a3x", g.a3x, [
    -0.0234375, -0.04851973684210526, -0.0725415512465374, -0.25554016620498615,
    -0.47368421052631576, 1.0,
  ])
  expect_array("flat c3x", g.c3x, [
    0.0234375, 0.039884868421052634, 0.04929882271468144, 0.12465373961218837, 0.23684210526315788,
    0.01953125, 0.023848684210526317, 0.045100415512465374, 0.05765235457063712,
    0.013671875, 0.02206688596491228, 0.023646698984302866, 0.013671875, 0.012232730263157895,
    0.008203125,
  ])
  expect_array("flat c4x", g.c4x, [
    0.00646020646020646, 0.0047344468397099975, 0.02931712793208638, -0.023559010525040558,
    -0.17677797375466978, 0.6528445205775958, 0.000111000111000111, 0.002316591790276001,
    -0.009000028390610109, -0.015715498963785886, 0.019641997083852197, 0.0007459207459207459,
    -0.003722125827388985, -0.004016715817269834, 0.006599940047964541, -0.0021565735851450138,
    -0.0014662029699623685, 0.0031041025105132745, -0.0009472009472009472, 0.0017199175093911938,
    0.0012916376552740189,
  ])
  let g = Geodesic::new(6.4e6, -0.006666666666666667).unwrap()
  expect_array("prolate a3x", g.a3x, [
    -0.0234375, -0.04677117940199336, -0.061877766249820644, -0.24958057858081037,
    -0.5016611295681063, 1.0,
  ])
  expect_array("prolate c3x", g.c3x, [
    0.0234375, 0.039010589700996676, 0.04671909664352491, 0.12499862032427898, 0.25083056478405313,
    0.01953125, 0.023411544850498338, 0.046978303219611266, 0.06281180671295018,
    0.013671875, 0.023524017165005535, 0.02619768499611851, 0.013671875, 0.013762718023255814,
    0.008203125,
  ])
  expect_array("prolate c4x", g.c4x, [
    0.00646020646020646, 0.0033829588646864393, 0.035273420253718483, -0.018706645318666684,
    -0.20152211233789505, 0.6675534429164468, 0.000111000111000111, 0.003535580944218818,
    -0.009548904583175727, -0.019273571595601585, 0.02239134581532167, 0.0007459207459207459,
    -0.004183221724749964, -0.005153415302972151, 0.0076867515871632385, -0.0021565735851450138,
    -0.0020113409766945598, 0.0036633082361054456, -0.0009472009472009472, 0.0020732476989398364,
    0.0012916376552740189,
  ])
}

///|
test "a3f, c3f and c4f evaluate the expansions at eps" {
  let g = Geodesic::wgs84()
  expect_same("wgs84 a3f(0.1)", g.a3f(0.1), 0.9475141304153929)
  let c3 = FixedArray::make(6, 0.0)
  g.c3f(0.1, c3)
  expect_array("wgs84 c3f(0.1)", c3, [
    0.0, 0.026259112883792415, 0.0006727893786459742, 0.000028439122423098365, 0.0000014993146317559826,
    8.203125000000004e-8,
  ])
  let c4 = FixedArray::make(6, 0.0)
  g.c4f(0.1, c4)
  expect_array("wgs84 c4f(0.1)", c4, [
    0.6461387519437432, 0.00201519403267461, 0.00007040082859269781, 0.000003392599518425373,
    1.9469448966116794e-7, 1.2916376552740194e-8,
  ])
  let g = Geodesic::wgs84()
  expect_same("wgs84 a3f(-0.03)", g.a3f(-0.03), 1.0147512822976745)
  let c3 = FixedArray::make(6, 0.0)
  g.c3f(-0.03, c3)
  expect_array("wgs84 c3f(-0.03)", c3, [
    0.0, -0.00737614282105482, 0.000054862710889170464, -6.823849919745984e-7, 1.0704800079723454e-8,
    -1.993359375e-10,
  ])
  let c4 = FixedArray::make(6, 0.0)
  g.c4f(-0.03, c4)
  expect_array("wgs84 c4f(-0.03)", c4, [
    0.6721778549805659, -0.0006808918782234824, 0.000006959251606604806, -9.90188300584093e-8,
    1.6767656259957195e-9, -3.138679502315866e-11,
  ])
  let g = Geodesic::new(6.4e6, 0.1).unwrap()
  expect_same("flat a3f(0.1)", g.a3f(0.1), 0.9499985493853879)
  let c3 = FixedArray::make(6, 0.0)
  g.c3f(0.1, c3)
  expect_array("flat c3f(0.1)", c3, [
    0.0, 0.024984269606994458, 0.0006242041421398893, 0.000025990106330794098, 0.0000013599917763157901,
    8.203125000000004e-8,
  ])
  let c4 = FixedArray::make(6, 0.0)
  g.c4f(0.1, c4)
  expect_array("flat c4f(0.1)", c4, [
    0.6349609882715591, 0.0017982774595368884, 0.00006161793128709589, 0.000002935916477665588,
    1.6251974146710994e-7, 1.2916376552740194e-8,
  ])
  let g = Geodesic::new(6.4e6, 0.1).unwrap()
  expect_same("flat a3f(-0.03)", g.a3f(-0.03), 1.013982460056633)
  let c3 = FixedArray::make(6, 0.0)
  g.c3f(-0.03, c3)
  expect_array("flat c3f(-0.03)", c3, [
    0.0, -0.006994374123244892, 0.00005068825071957237, -6.209189215070984e-7, 9.576284950657895e-9,
    -1.993359375e-10,
  ])
  let c4 = FixedArray::make(6, 0.0)
  g.c4f(-0.03, c4)
  expect_array("flat c4f(-0.03)", c4, [
    0.6581258687962281, -0.0006031589870743793, 0.0000060453643224400604, -8.49459874514089e-8,
    1.41615016562385e-9, -3.138679502315866e-11,
  ])
}

///|
test "lengths gives the distance, the reduced length or both" {
  let c = Coeffs::new()
  let (s12b, m12b, m0) = lengths(
    0.012, 1.2, 0.6, 0.8, 1.0012, -0.28, 0.96, 1.0003, true, true, c,
  )
  expect_same(
    "lengths at eps 0.012, distance true, reduced true: s12b", s12b, 1.223726364363716,
  )
  expect_same(
    "lengths at eps 0.012, distance true, reduced true: m12b", m12b, -0.8368547981992659,
  )
  expect_same(
    "lengths at eps 0.012, distance true, reduced true: m0", m0, 0.0241466156814687,
  )
  let (s12b, m12b, m0) = lengths(
    0.012, 1.2, 0.6, 0.8, 1.0012, -0.28, 0.96, 1.0003, false, true, c,
  )
  expect_same(
    "lengths at eps 0.012, distance false, reduced true: s12b", s12b, nan,
  )
  expect_same(
    "lengths at eps 0.012, distance false, reduced true: m12b", m12b, -0.8368547981992659,
  )
  expect_same(
    "lengths at eps 0.012, distance false, reduced true: m0", m0, 0.0241466156814687,
  )
  let (s12b, m12b, _) = lengths(
    0.012, 1.2, 0.6, 0.8, 1.0012, -0.28, 0.96, 1.0003, true, false, c,
  )
  expect_same(
    "lengths at eps 0.012, distance true, reduced false: s12b", s12b, 1.223726364363716,
  )
  expect_same(
    "lengths at eps 0.012, distance true, reduced false: m12b", m12b, nan,
  )
  let (s12b, m12b, m0) = lengths(
    -0.05, 2.9, -0.8, 0.6, 0.997, 0.96, -0.28, 0.9991, true, true, c,
  )
  expect_same(
    "lengths at eps -0.05, distance true, reduced true: s12b", s12b, 2.773626156674242,
  )
  expect_same(
    "lengths at eps -0.05, distance true, reduced true: m12b", m12b, 0.3080726868089735,
  )
  expect_same(
    "lengths at eps -0.05, distance true, reduced true: m0", m0, -0.09768089091747925,
  )
  let (s12b, m12b, m0) = lengths(
    -0.05, 2.9, -0.8, 0.6, 0.997, 0.96, -0.28, 0.9991, false, true, c,
  )
  expect_same(
    "lengths at eps -0.05, distance false, reduced true: s12b", s12b, nan,
  )
  expect_same(
    "lengths at eps -0.05, distance false, reduced true: m12b", m12b, 0.3080726868089735,
  )
  expect_same(
    "lengths at eps -0.05, distance false, reduced true: m0", m0, -0.09768089091747925,
  )
  let (s12b, m12b, _) = lengths(
    -0.05, 2.9, -0.8, 0.6, 0.997, 0.96, -0.28, 0.9991, true, false, c,
  )
  expect_same(
    "lengths at eps -0.05, distance true, reduced false: s12b", s12b, 2.773626156674242,
  )
  expect_same(
    "lengths at eps -0.05, distance true, reduced false: m12b", m12b, nan,
  )
}
