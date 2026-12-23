import 'dart:ui';

import 'motion.dart';

// Short names keep the table readable.
Offset _o(double x, double y) => Offset(x, y);
(Offset, Offset) _both(double x, double y) => (_o(x, y), _o(x, y));
(Offset, Offset) _two(double x1, double y1, double x2, double y2) =>
    (_o(x1, y1), _o(x2, y2));

/// Mirror pair for front views: [x] out from the middle on both sides.
(Offset, Offset) _wide(double x, double y) => (_o(-x, y), _o(x, y));

Pose _p(
  double x,
  double y,
  double lean,
  (Offset, Offset) hands,
  (Offset, Offset) feet, {
  bool planted = false,
  double look = 0,
  (double, double) bend = (1, 1),
  double arch = 0,
}) =>
    Pose(_o(x, y), lean, hands, feet,
        planted: planted, look: look, bend: bend, arch: arch);

final _down = _two(.06, -.54, -.02, -.54);
final _feet = _two(.02, 0, -.04, 0);
final _apart = _wide(.13, 0);
final _hang = _wide(.05, -.555);

const _side = MotionView.side;
const _front = MotionView.front;

Motion _squat(
  (Offset, Offset) top,
  (Offset, Offset) low, {
  Set<Prop> props = const {},
}) =>
    Motion(
      _side,
      [
        _p(0, .858, 2, top, _feet),
        _p(-.27, .40, 38, low, _feet, look: -25),
      ],
      props: props,
    );

Motion _plank(double hipHigh, double hipLow, double shoulderDrop) => Motion(
      _side,
      [
        _p(0, hipHigh, 74, _both(.50, 0), _both(-.82, .13), planted: true),
        _p(.03, hipLow, 74 + shoulderDrop, _both(.50, 0), _both(-.80, .13),
            planted: true),
      ],
    );

/// How each exercise in the catalog looks. A test keeps this complete.
final Map<String, Motion> exerciseMotions = {
  // --- push
  'ex-pushup-0001': _plank(.37, .19, 12),
  'ex-kneepush-0001': Motion(_side, [
    _p(0, .30, 66, _both(.47, 0), _both(-.62, .29), planted: true),
    _p(.06, .16, 78, _both(.47, 0), _both(-.60, .29), planted: true),
  ]),
  'ex-inclinepush-0001': Motion(
    _side,
    [
      _p(0, .72, 42, _both(.62, .62), _both(-.44, .12), planted: true),
      _p(.09, .62, 46, _both(.62, .62), _both(-.44, .12), planted: true),
    ],
    props: {Prop.table},
    propX: .58,
  ),
  'ex-wallpush-0001': Motion(
    _side,
    [
      _p(0, .84, 12, _both(.62, 1.24), _both(-.10, 0), planted: true),
      _p(.14, .82, 20, _both(.62, 1.24), _both(-.10, 0), planted: true),
    ],
    props: {Prop.wall},
    propX: .66,
  ),
  'ex-dip-0001': Motion(
    _side,
    [
      _p(.14, .48, 0, _both(-.04, .46), _both(.66, 0), planted: true),
      _p(.16, .26, 2, _both(-.04, .46), _both(.66, 0), planted: true),
    ],
    props: {Prop.chair},
    propX: -.20,
  ),
  'ex-press-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _wide(.10, .06), _apart),
      _p(0, .858, 0, _wide(.03, .54), _apart),
    ],
    props: {Prop.dumbbells},
  ),
  'ex-lateral-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _hang, _apart),
      _p(0, .858, 0, _wide(.54, -.02), _apart),
    ],
    props: {Prop.dumbbells},
  ),
  'ex-floorpress-0001': Motion(
    _side,
    [
      _p(0, .10, -90, _both(.06, .28), _both(.48, 0)),
      _p(0, .10, -90, _both(.03, .54), _both(.48, 0)),
    ],
    props: {Prop.dumbbells},
    elbows: 1,
  ),
  // --- legs
  'ex-squat-0001': _squat(_down, _both(.50, .02)),
  'ex-goblet-0001': _squat(
    _both(.20, -.16),
    _both(.22, -.14),
    props: {Prop.oneDumbbell},
  ),
  'ex-sumosquat-0001': Motion(_front, [
    _p(0, .78, 0, _wide(-.13, -.16), _wide(.36, 0)),
    _p(0, .44, 0, _wide(-.13, -.16), _wide(.36, 0)),
  ]),
  'ex-dbsumo-0001': Motion(
    _front,
    [
      _p(0, .78, 0, _wide(-.14, -.52), _wide(.36, 0)),
      _p(0, .46, 0, _wide(-.14, -.52), _wide(.36, 0)),
    ],
    props: {Prop.oneDumbbell},
  ),
  'ex-lunge-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _down, _feet),
      _p(-.20, .48, 4, _down, _two(.06, 0, -.62, .12)),
    ],
    otherSide: true,
    seconds: 5,
  ),
  'ex-sidelunge-0001': Motion(
    _front,
    [
      _p(0, .84, 0, _wide(-.13, -.16), _apart),
      _p(.22, .50, 10, _wide(-.13, -.16), _two(-.50, 0, .34, 0)),
    ],
    otherSide: true,
    seconds: 5,
  ),
  'ex-sitstand-0001': Motion(
    _side,
    [
      _p(-.40, .47, 4, _both(.30, -.22), _both(.04, 0)),
      _p(-.26, .52, 40, _both(.44, -.12), _both(.04, 0)),
      _p(0, .858, 0, _down, _both(.04, 0)),
    ],
    props: {Prop.chair},
    propX: -.42,
    seconds: 4,
  ),
  'ex-calfraise-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _both(.38, 1.05), _feet, planted: true),
      _p(.03, .95, 0, _both(.38, 1.05), _two(.02, .10, -.04, .10),
          planted: true),
    ],
    props: {Prop.wall},
    propX: .42,
    seconds: 2.4,
  ),
  'ex-legraise-0001': Motion(_side, [
    _p(0, .09, -90, _both(.55, -.06), _two(.85, .06, .46, 0)),
    _p(0, .09, -90, _both(.55, -.06), _two(.68, .58, .46, 0)),
  ]),
  'ex-wallsit-0001': Motion(
    _side,
    [
      _p(0, .45, 0, _both(.18, -.40), _both(.42, 0)),
      _p(0, .46, 0, _both(.18, -.40), _both(.42, 0)),
    ],
    props: {Prop.wall},
    propX: -.11,
  ),
  // --- hips and glutes
  'ex-rdl-0001': Motion(
    _side,
    [
      _p(0, .858, 2, _both(.06, -.54), _feet),
      _p(-.20, .78, 74, _both(-.03, -.55), _feet, look: -30),
    ],
    props: {Prop.dumbbells},
    seconds: 3.6,
  ),
  'ex-bridge-0001': Motion(_side, [
    _p(0, .09, -90, _both(.55, -.06), _both(.42, 0)),
    _p(-.03, .36, -122, _both(.55, -.05), _both(.42, 0), look: 32),
  ]),
  'ex-dbbridge-0001': Motion(
    _side,
    [
      _p(0, .10, -90, _both(.46, .10), _both(.42, 0)),
      _p(-.03, .36, -122, _both(.44, .36), _both(.42, 0), look: 32),
    ],
    props: {Prop.hipDumbbell},
    elbows: 1,
  ),
  'ex-onelegbridge-0001': Motion(_side, [
    _p(0, .09, -90, _both(.55, -.06), _two(.78, .42, .42, 0)),
    _p(-.03, .36, -122, _both(.55, -.05), _two(.70, .78, .42, 0), look: 32),
  ]),
  'ex-sideleg-0001': Motion(_front, [
    _p(0, .11, -90, _two(-.12, .22, .10, .06), _two(.86, .03, .86, .20)),
    _p(0, .11, -90, _two(-.12, .22, .10, .06), _two(.86, .03, .68, .70)),
  ]),
  'ex-clam-0001': Motion(_front, [
    _p(0, .11, -90, _two(-.12, .22, .10, .06), _two(.58, .05, .58, .13),
        bend: (.12, .12)),
    _p(0, .11, -90, _two(-.12, .22, .10, .06), _two(.58, .05, .58, .13),
        bend: (.12, .95)),
  ]),
  'ex-kickback-0001': Motion(
    _side,
    [
      _p(0, .858, 4, _both(.42, 1.10), _feet, planted: true),
      _p(.02, .858, 14, _both(.42, 1.10), _two(-.56, .22, -.02, 0),
          planted: true),
    ],
    props: {Prop.wall},
    propX: .46,
  ),
  // --- pull
  'ex-row-0001': Motion(
    _side,
    [
      _p(-.12, .74, 62, _both(.04, -.54), _feet, look: -20),
      _p(-.12, .74, 62, _both(-.24, -.20), _feet, look: -20),
    ],
    props: {Prop.dumbbells},
    elbows: -1,
  ),
  'ex-supportedrow-0001': Motion(
    _side,
    [
      _p(-.12, .74, 62, _two(.02, -.54, .22, -.52), _two(-.30, 0, .10, 0),
          look: -20),
      _p(-.12, .74, 62, _two(-.24, -.20, .22, -.52), _two(-.30, 0, .10, 0),
          look: -20),
    ],
    props: {Prop.chair, Prop.dumbbells},
    propX: .62,
  ),
  'ex-curl-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _both(.05, -.55), _feet),
      _p(0, .858, 0, _both(.20, -.10), _feet),
    ],
    props: {Prop.dumbbells},
  ),
  'ex-squeeze-0001': Motion(_side, [
    _p(0, .858, 0, _both(.38, -.20), _feet),
    _p(0, .858, -4, _both(.04, -.24), _feet),
  ]),
  'ex-wallangel-0001': Motion(_front, [
    _p(0, .858, 0, _wide(.27, .20), _apart),
    _p(0, .858, 0, _wide(.12, .52), _apart),
  ]),
  'ex-snowangel-0001': Motion(_front, [
    _p(0, .858, 0, _wide(.16, -.52), _apart),
    _p(0, .858, 0, _wide(.54, .02), _apart),
    _p(0, .858, 0, _wide(.12, .54), _apart),
    _p(0, .858, 0, _wide(.54, .02), _apart),
  ], seconds: 5),
  // --- core
  'ex-plank-0001': Motion(_side, [
    _p(0, .26, 82, _both(.72, .03), _both(-.84, .13), planted: true),
    _p(0, .275, 81, _both(.72, .03), _both(-.84, .13), planted: true),
  ]),
  'ex-sideplank-0001': Motion(_front, [
    _p(0, .26, -72, _two(-.44, -.21, .02, .50), _two(.825, .04, .83, .12)),
    _p(0, .32, -66, _two(-.18, -.34, .02, .52), _two(.80, .04, .82, .11)),
  ]),
  'ex-birddog-0001': Motion(
    _side,
    [
      _p(0, .46, 86, _both(.02, -.50), _both(-.40, .06)),
      _p(0, .46, 86, _two(.54, .06, .02, -.50), _two(-.40, .06, -.84, .50)),
    ],
    otherSide: true,
    seconds: 5,
  ),
  'ex-deadbug-0001': Motion(
    _side,
    [
      _p(0, .10, -90, _both(.02, .54), _both(.42, .52)),
      _p(0, .10, -90, _two(-.50, .12, .02, .54), _two(.42, .52, .84, .16)),
    ],
    otherSide: true,
    seconds: 5,
  ),
  'ex-bicycle-0001': Motion(
    _side,
    [
      _p(0, .10, -58, _both(.04, .16), _two(.36, .46, .82, .22), look: 24),
      _p(0, .10, -58, _both(.04, .16), _two(.82, .22, .36, .46), look: 24),
    ],
    seconds: 2.4,
    elbows: 1,
  ),
  'ex-sidecrunch-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _wide(.02, .20), _apart),
      _p(0, .858, 14, _wide(.02, .20), _two(-.10, 0, .30, .46)),
    ],
    otherSide: true,
    seconds: 3.4,
  ),
  // --- heart rate up
  'ex-jacks-0001': Motion(_front, [
    _p(0, .858, 0, _hang, _wide(.08, 0)),
    _p(0, .84, 0, _wide(.10, .54), _wide(.38, 0)),
  ], seconds: 1.3),
  'ex-stepjack-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _hang, _wide(.08, 0)),
      _p(.10, .83, 0, _wide(.10, .54), _two(-.08, 0, .42, 0)),
    ],
    otherSide: true,
    seconds: 3,
  ),
  'ex-march-0001': _march(.38, 2),
  'ex-highknees-0001': _march(.50, 1),
  'ex-easymarch-0001': _march(.24, 2.8),
  'ex-slowbreath-0001': _march(.16, 4),
  'ex-steptouch-0001': Motion(_front, [
    _p(-.16, .85, 0, _wide(.12, -.50), _two(-.24, 0, -.10, 0)),
    _p(0, .82, 0, _wide(.30, -.26), _two(-.24, 0, .24, 0)),
    _p(.16, .85, 0, _wide(.12, -.50), _two(.10, 0, .24, 0)),
    _p(0, .82, 0, _wide(.30, -.26), _two(-.24, 0, .24, 0)),
  ], seconds: 3),
  'ex-boxing-0001': Motion(
    _side,
    [
      _p(0, .80, 6, _both(.18, .06), _two(.22, 0, -.24, .02)),
      _p(.03, .80, 10, _two(.55, .02, .16, .06), _two(.22, 0, -.24, .02)),
      _p(0, .80, 6, _both(.18, .06), _two(.22, 0, -.24, .02)),
      _p(.05, .80, 12, _two(.16, .06, .55, .02), _two(.22, 0, -.24, .02)),
    ],
    seconds: 2,
  ),
  'ex-kneedrive-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _two(.10, .54, .04, .54), _two(-.16, .02, 0, 0)),
      _p(0, .858, 6, _two(.30, -.26, .28, -.26), _two(.22, .48, 0, 0)),
    ],
    otherSide: true,
    seconds: 3.4,
  ),
  'ex-sideskater-0001': Motion(
    _front,
    [
      _p(.22, .70, 8, _two(.20, -.40, .10, -.44), _two(-.12, .08, .30, 0)),
      _p(0, .80, 0, _wide(.14, -.44), _two(-.20, 0, .20, 0)),
    ],
    otherSide: true,
    seconds: 3,
  ),
  'ex-climber-0001': Motion(
    _side,
    [
      _p(0, .40, 70, _both(.47, 0), _two(.12, .12, -.80, .13), planted: true),
      _p(0, .40, 70, _both(.47, 0), _two(-.80, .13, .12, .12), planted: true),
    ],
    seconds: 1.2,
  ),
  'ex-squatjump-0001': Motion(
    _side,
    [
      _p(-.25, .42, 38, _both(-.20, -.42), _feet, look: -25),
      _p(0, 1.10, 0, _both(.10, .52), _two(.02, .24, -.04, .24)),
      _p(-.04, .80, 8, _down, _feet),
    ],
    seconds: 2.4,
  ),
  'ex-burpee-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _down, _feet),
      _p(-.18, .38, 68, _both(.32, 0), _feet),
      _p(-.12, .37, 74, _both(.38, 0), _both(-.93, .13)),
      _p(-.18, .38, 68, _both(.32, 0), _feet),
      _p(0, 1.05, 0, _both(.06, .54), _two(.02, .20, -.04, .20)),
    ].map(_plantLow).toList(),
    seconds: 5,
  ),
  // --- balance, warm-up, cool-down
  'ex-oneleg-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _wide(.30, -.40), _wide(.09, 0)),
      _p(-.06, .858, 0, _wide(.44, -.24), _two(-.09, 0, .16, .34)),
    ],
    otherSide: true,
    seconds: 7,
  ),
  'ex-heeltoe-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _two(.30, -.44, -.28, -.44), _two(-.14, 0, .12, 0)),
      _p(.02, .858, 0, _two(.30, -.44, -.28, -.44), _two(.02, .14, .02, 0)),
      _p(0, .858, 0, _two(.30, -.44, -.28, -.44), _two(.12, 0, -.14, 0)),
      _p(.02, .858, 0, _two(.30, -.44, -.28, -.44), _two(.02, 0, .02, .14)),
    ],
    seconds: 5,
  ),
  'ex-armcircle-0001': Motion(_front, [
    _p(0, .858, 0, _hang, _apart),
    _p(0, .858, 0, _wide(.54, 0), _apart),
    _p(0, .858, 0, _wide(.05, .55), _apart),
    _p(0, .858, 0, _wide(.54, 0), _apart),
  ], seconds: 3.4),
  'ex-hipcircle-0001': Motion(_front, [
    _p(-.10, .845, 8, _wide(.02, -.42), _wide(.20, 0)),
    _p(0, .835, 0, _wide(.02, -.42), _wide(.20, 0)),
    _p(.10, .845, -8, _wide(.02, -.42), _wide(.20, 0)),
    _p(0, .85, 0, _wide(.02, -.42), _wide(.20, 0)),
  ], seconds: 3.4),
  'ex-sidebend-0001': Motion(
    _front,
    [
      _p(0, .856, 0, _hang, _wide(.16, 0)),
      _p(-.05, .853, 20, _two(.28, .46, .02, -.52), _wide(.16, 0)),
    ],
    otherSide: true,
    seconds: 7,
  ),
  'ex-calfstretch-0001': Motion(
    _side,
    [
      _p(-.08, .78, 14, _both(.46, 1.20), _two(.16, 0, -.50, 0), planted: true),
      _p(.02, .73, 20, _both(.46, 1.20), _two(.16, 0, -.50, 0), planted: true),
    ],
    props: {Prop.wall},
    propX: .50,
    seconds: 5,
  ),
  'ex-chestopen-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _both(-.10, -.53), _feet),
      _p(.02, .858, -8, _both(-.38, -.38), _feet, look: -8),
    ],
    seconds: 5,
    elbows: -1,
  ),
  // --- pelvic floor and breathing
  'ex-kegelhold-0001': Motion(
    _side,
    [
      _p(0, .09, -90, _both(.55, -.06), _both(.42, 0)),
      _p(0, .09, -90, _both(.55, -.06), _both(.42, 0)),
    ],
    seconds: 6,
    squeeze: true,
  ),
  'ex-kegelquick-0001': Motion(
    _side,
    [
      _p(-.40, .47, 2, _both(.28, -.36), _both(.04, 0)),
      _p(-.40, .47, 2, _both(.28, -.36), _both(.04, 0)),
    ],
    props: {Prop.chair},
    propX: -.42,
    seconds: 2,
    squeeze: true,
  ),
  'ex-pelvictilt-0001': Motion(_side, [
    _p(0, .11, -90, _both(.55, -.06), _both(.42, 0), arch: -.03),
    _p(0, .13, -95, _both(.55, -.05), _both(.42, 0), arch: .02, look: 5),
  ], seconds: 5),
  'ex-bellybreath-0001': Motion(
    _side,
    [
      _p(0, .09, -90, _both(.36, .10), _both(.42, 0)),
      _p(0, .09, -90, _both(.36, .145), _both(.42, 0), arch: -.02),
    ],
    elbows: 1,
    seconds: 8,
  ),
  'ex-heelslide-0001': Motion(
    _side,
    [
      _p(0, .09, -90, _both(.55, -.06), _both(.42, 0)),
      _p(0, .09, -90, _both(.55, -.06), _two(.84, .02, .42, 0)),
    ],
    otherSide: true,
    seconds: 7,
  ),
  'ex-toetap-0001': Motion(
    _side,
    [
      _p(0, .10, -90, _both(.55, -.06), _both(.42, .52)),
      _p(0, .10, -90, _both(.55, -.06), _two(.60, .06, .42, .52)),
    ],
    otherSide: true,
    seconds: 5,
  ),
  'ex-kneeplank-0001': Motion(_side, [
    _p(0, .25, 78, _both(.70, .03), _both(-.62, .30), planted: true),
    _p(0, .262, 77, _both(.70, .03), _both(-.62, .30), planted: true),
  ]),
  'ex-necktilt-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _hang, _apart),
      _p(0, .858, 0, _hang, _apart, look: 26),
    ],
    otherSide: true,
    seconds: 9,
  ),
  'ex-legswall-0001': Motion(
    _side,
    [
      _p(0, .09, -90, _both(.55, -.06), _both(.12, .93)),
      _p(0, .09, -90, _both(.55, -.06), _both(.13, .93)),
    ],
    props: {Prop.wall},
    propX: .25,
    seconds: 6,
  ),
  // --- stretches
  'ex-childpose-0001': Motion(_side, [
    _p(-.30, .23, 92, _both(.55, -.16), _both(-.36, .03), arch: .03),
    _p(-.33, .20, 95, _both(.555, -.14), _both(-.36, .03), arch: .05),
  ], seconds: 8),
  'ex-catcow-0001': Motion(_side, [
    _p(0, .46, 86, _both(.02, -.50), _both(-.40, .04), arch: .08, look: 40),
    _p(0, .46, 86, _both(.02, -.50), _both(-.40, .04), arch: -.06, look: -35),
  ], seconds: 6),
  'ex-cobra-0001': Motion(_side, [
    _p(0, .09, 86, _both(.50, 0), _both(-.85, .04), planted: true),
    _p(0, .09, 48, _both(.42, 0), _both(-.85, .04),
        planted: true, arch: -.05, look: -30),
  ], seconds: 6),
  'ex-hipflexor-0001': Motion(_side, [
    _p(-.10, .52, 2, _both(.20, -.40), _two(.34, 0, -.52, .06)),
    _p(.04, .47, -2, _both(.20, -.40), _two(.34, 0, -.52, .06)),
  ], seconds: 7),
  'ex-hamstretch-0001': Motion(_side, [
    _p(-.08, .82, 8, _both(.16, -.48), _two(.34, .02, -.10, 0)),
    _p(-.20, .76, 52, _both(.10, -.50), _two(.34, .02, -.10, 0), look: -20),
  ], seconds: 7),
  'ex-quadstretch-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _two(-.06, -.54, .36, -.16), _two(-.12, .12, 0, 0)),
      _p(0, .858, 2, _two(-.20, -.50, .36, -.16), _two(-.18, .80, 0, 0)),
    ],
    props: {Prop.wall},
    propX: .46,
    seconds: 7,
  ),
  'ex-kneechest-0001': Motion(
    _side,
    [
      _p(0, .09, -90, _two(.44, .20, .55, -.06), _two(.40, .30, .85, .05)),
      _p(0, .09, -90, _two(.28, .36, .55, -.06), _two(.16, .30, .85, .05)),
    ],
    elbows: 1,
    otherSide: true,
    seconds: 10,
  ),
  // --- more strength
  'ex-splitsquat-0001': Motion(_side, [
    _p(-.06, .79, 2, _down, _two(.24, 0, -.44, .12)),
    _p(-.10, .50, 4, _down, _two(.24, 0, -.54, .12)),
  ]),
  'ex-donkeykick-0001': Motion(_side, [
    _p(0, .46, 86, _both(.02, -.50), _both(-.40, .06)),
    _p(0, .46, 86, _both(.02, -.50), _two(-.42, .90, -.40, .06)),
  ]),
  'ex-crunch-0001': Motion(
    _side,
    [
      _p(0, .09, -88, _both(.02, .16), _both(.42, 0)),
      _p(0, .09, -66, _both(.05, .15), _both(.42, 0), look: 22, arch: .04),
    ],
    elbows: 1,
    seconds: 3.4,
  ),
  'ex-hollowhold-0001': Motion(_side, [
    _p(0, .09, -74, _both(-.46, .28), _both(.82, .26), look: 18, arch: .03),
    _p(0, .09, -72, _both(-.46, .30), _both(.82, .30), look: 18, arch: .03),
  ], seconds: 5),
  'ex-superman-0001': Motion(_side, [
    _p(0, .09, 90, _both(.55, -.04), _both(-.85, .03)),
    _p(0, .09, 78, _both(.54, .10), _both(-.83, .24), look: -12, arch: -.03),
  ]),
  'ex-shouldertap-0001': Motion(
    _side,
    [
      _p(0, .37, 74, _both(.50, 0), _both(-.80, .13), planted: true),
      _p(0, .37, 74, _two(.52, .42, .50, 0), _both(-.80, .13), planted: true),
    ],
    otherSide: true,
    seconds: 3.4,
  ),
  'ex-pikepush-0001': Motion(_side, [
    _p(0, .80, 128, _both(.64, 0), _both(-.28, .10), planted: true, look: 20),
    _p(.02, .74, 142, _both(.64, 0), _both(-.28, .10), planted: true, look: 5),
  ]),
  'ex-tricepsext-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _both(.03, .54), _feet),
      _p(0, .858, 0, _both(-.16, .20), _feet),
    ],
    props: {Prop.oneDumbbell},
    elbows: 1,
  ),
  'ex-buttkicks-0001': Motion(
    _side,
    [
      _p(0, .858, 4, _two(.24, -.36, -.16, -.40), _two(-.32, .56, 0, 0)),
      _p(0, .85, 4, _two(-.16, -.40, .24, -.36), _two(0, 0, -.32, .56)),
    ],
    seconds: 1.1,
  ),
  'ex-seatedmarch-0001': Motion(
    _side,
    [
      _p(-.40, .47, 0, _two(-.10, -.42, .24, -.34), _two(.02, .22, .04, 0)),
      _p(-.40, .47, 0, _two(.24, -.34, -.10, -.42), _two(.04, 0, .02, .22)),
    ],
    props: {Prop.chair},
    propX: -.42,
    seconds: 2,
  ),
  // --- with equipment
  'ex-dblunge-0001': Motion(
    _side,
    [
      _p(0, .858, 0, _both(.02, -.555), _feet),
      _p(.24, .47, 4, _both(0, -.555), _two(.55, 0, -.22, .08)),
    ],
    props: {Prop.dumbbells},
    otherSide: true,
  ),
  'ex-barbellsquat-0001': _squat(
    _both(.09, -.06),
    _both(.09, -.06),
    props: {Prop.backBarbell},
  ),
  'ex-deadlift-0001': Motion(
    _side,
    [
      _p(-.32, .52, 56, _both(.02, -.555), _feet, look: -30),
      _p(0, .858, 0, _both(.05, -.55), _feet),
    ],
    props: {Prop.barbell},
    seconds: 3.6,
  ),
  'ex-benchpress-0001': Motion(
    _side,
    [
      _p(0, .52, -90, _both(.06, .20), _both(.40, 0)),
      _p(0, .52, -90, _both(.03, .54), _both(.40, 0)),
    ],
    props: {Prop.bench, Prop.barbell},
    elbows: 1,
  ),
  'ex-barbellrow-0001': Motion(
    _side,
    [
      _p(-.12, .74, 62, _both(.04, -.54), _feet, look: -20),
      _p(-.12, .74, 62, _both(-.20, -.22), _feet, look: -20),
    ],
    props: {Prop.barbell},
  ),
  'ex-barbellpress-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _wide(.06, .04), _apart),
      _p(0, .858, 0, _wide(.08, .54), _apart),
    ],
    props: {Prop.barbell},
  ),
  'ex-kbgoblet-0001': _squat(
    _both(.20, -.12),
    _both(.22, -.10),
    props: {Prop.kettlebell},
  ),
  'ex-kbdeadlift-0001': Motion(
    _side,
    [
      _p(-.30, .54, 58, _both(-.06, -.52), _feet, look: -30),
      _p(0, .858, 0, _both(.06, -.55), _feet),
    ],
    props: {Prop.kettlebell},
    seconds: 3.4,
  ),
  'ex-kbswing-0001': Motion(
    _side,
    [
      _p(-.26, .70, 62, _both(-.36, -.42), _feet, look: -25),
      _p(0, .858, -3, _both(.55, -.02), _feet),
    ],
    props: {Prop.kettlebell},
    seconds: 2,
  ),
  'ex-bandrow-0001': Motion(
    _side,
    [
      _p(0, .85, 0, _both(.53, -.12), _two(.14, 0, -.14, 0)),
      _p(0, .85, -3, _both(.06, -.24), _two(.14, 0, -.14, 0)),
    ],
    props: {Prop.band},
    anchor: _o(1.15, 1.2),
  ),
  'ex-bandpress-0001': Motion(
    _side,
    [
      _p(0, .85, 3, _both(.12, -.14), _two(.18, 0, -.16, 0)),
      _p(0, .85, 3, _both(.54, -.06), _two(.18, 0, -.16, 0)),
    ],
    props: {Prop.band},
    anchor: _o(-.85, 1.18),
  ),
  'ex-bandapart-0001': Motion(
    _front,
    [
      _p(0, .858, 0, _wide(-.02, -.08), _apart),
      _p(0, .858, 0, _wide(.54, -.02), _apart),
    ],
    props: {Prop.band},
  ),
  'ex-bandwalk-0001': Motion(
    _front,
    [
      _p(-.10, .78, 0, _wide(-.10, -.26), _two(-.24, 0, .04, 0),
          bend: (.6, .6)),
      _p(.02, .77, 0, _wide(-.10, -.26), _two(-.24, 0, .28, 0),
          bend: (.6, .6)),
      _p(.14, .78, 0, _wide(-.10, -.26), _two(-.02, 0, .28, 0),
          bend: (.6, .6)),
    ],
    props: {Prop.kneeBand},
  ),
  'ex-pullup-0001': Motion(
    _front,
    [
      _p(0, 1.02, 0, _wide(.28, 2.04), _wide(.07, .18), planted: true),
      _p(0, 1.34, 0, _wide(.28, 2.04), _wide(.07, .50), planted: true),
    ],
    props: {Prop.highBar},
  ),
  'ex-hangknee-0001': Motion(
    _side,
    [
      _p(0, 1.0, 0, _both(.02, 2.04), _both(-.02, .15), planted: true),
      _p(-.04, 1.02, -8, _both(.02, 2.04), _both(.30, .78), planted: true),
    ],
    props: {Prop.highBar},
  ),
  'ex-latpulldown-0001': Motion(
    _front,
    [
      _p(0, .48, 0, _wide(.16, .50), _wide(.17, 0), bend: (.3, .3)),
      _p(0, .48, 0, _wide(.16, .06), _wide(.17, 0), bend: (.3, .3)),
    ],
    props: {Prop.seat, Prop.cable},
    anchor: _o(0, 1.86),
  ),
  'ex-cablerow-0001': Motion(
    _side,
    [
      _p(0, .40, 8, _both(.50, -.18), _both(.72, .16)),
      _p(0, .40, -4, _both(.10, -.30), _both(.72, .16)),
    ],
    props: {Prop.bench, Prop.cable},
    anchor: _o(1.25, .66),
  ),
  'ex-facepull-0001': Motion(
    _side,
    [
      _p(0, .85, 0, _both(.54, .08), _two(.14, 0, -.14, 0)),
      _p(0, .85, -4, _both(.14, .14), _two(.14, 0, -.14, 0)),
    ],
    props: {Prop.cable},
    anchor: _o(1.2, 1.5),
  ),
  'ex-pushdown-0001': Motion(
    _side,
    [
      _p(0, .85, 6, _both(.24, -.14), _feet),
      _p(0, .85, 6, _both(.06, -.55), _feet),
    ],
    props: {Prop.cable},
    anchor: _o(.42, 1.95),
  ),
  'ex-chestpress-0001': Motion(
    _side,
    [
      _p(0, .48, -4, _both(.14, -.16), _both(.42, 0)),
      _p(0, .48, -4, _both(.54, -.08), _both(.42, 0)),
    ],
    props: {Prop.seat, Prop.cable},
    anchor: _o(.34, 1.6),
  ),
  'ex-shoulderpress-0001': Motion(
    _side,
    [
      _p(0, .48, -4, _both(.14, .06), _both(.42, 0)),
      _p(0, .48, -4, _both(.10, .54), _both(.42, 0)),
    ],
    props: {Prop.seat, Prop.cable},
    anchor: _o(-.42, 1.45),
  ),
  'ex-legpress-0001': Motion(
    _side,
    [
      _p(0, .32, -50, _both(.26, -.42), _both(.42, .62)),
      _p(0, .32, -50, _both(.26, -.42), _both(.70, .78)),
    ],
    props: {Prop.legPress},
  ),
  'ex-legext-0001': Motion(
    _side,
    [
      _p(0, .50, -6, _both(.06, -.47), _both(.40, .08)),
      _p(0, .50, -6, _both(.06, -.47), _both(.82, .42)),
    ],
    props: {Prop.seat, Prop.ankleRoller},
  ),
  'ex-legcurl-0001': Motion(
    _side,
    [
      _p(0, .50, -6, _both(.20, -.42), _both(.82, .42)),
      _p(0, .50, -6, _both(.20, -.42), _both(.34, .08)),
    ],
    props: {Prop.seat, Prop.ankleRoller},
  ),
  'ex-treadmill-0001': Motion(
    _side,
    [
      _p(0, .90, 3, _two(-.20, -.48, .24, -.44), _two(.28, .09, -.28, .13)),
      _p(0, .93, 3, _two(.02, -.53, .04, -.53), _two(.02, .08, -.06, .20)),
    ],
    props: {Prop.treadmill},
    otherSide: true,
    seconds: 1.4,
  ),
  'ex-bike-0001': Motion(
    _side,
    [
      _p(-.10, .92, 24, _both(.46, 1.10), _two(.16, .22, .16, .50),
          planted: true),
      _p(-.10, .92, 24, _both(.46, 1.10), _two(.02, .36, .30, .36),
          planted: true),
      _p(-.10, .92, 24, _both(.46, 1.10), _two(.16, .50, .16, .22),
          planted: true),
      _p(-.10, .92, 24, _both(.46, 1.10), _two(.30, .36, .02, .36),
          planted: true),
    ],
    props: {Prop.bike},
    seconds: 1.6,
  ),
  'ex-rower-0001': Motion(
    _side,
    [
      _p(.12, .36, 22, _both(.50, -.22), _both(.50, .24)),
      _p(-.32, .36, 4, _both(.52, -.18), _both(.50, .24)),
      _p(-.32, .36, -18, _both(.12, -.24), _both(.50, .24)),
    ],
    props: {Prop.rower, Prop.cable},
    anchor: _o(.92, .56),
  ),
};

/// Walking on the spot, knees to [knee] above the floor at the foot.
Motion _march(double lift, double seconds) => Motion(
      _side,
      [
        _p(0, .858, 0, _two(-.22, -.44, .26, -.36), _two(.20, lift, 0, 0)),
        _p(0, .84, 0, _two(.02, -.54, .02, -.54), _both(.0, 0)),
        _p(0, .858, 0, _two(.26, -.36, -.22, -.44), _two(0, 0, .20, lift)),
        _p(0, .84, 0, _two(.02, -.54, .02, -.54), _both(.0, 0)),
      ],
      seconds: seconds,
    );

/// In a burpee the hands reach the floor only while the body is low.
Pose _plantLow(Pose p) => p.hip.dy > .5
    ? p
    : Pose(p.hip, p.lean, p.hands, p.feet, planted: true, look: p.look);
