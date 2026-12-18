import 'eval_pages.dart';

/// Harder set: correct pages that look like they hide a slip (multi-step arithmetic, negatives, fractions, rough notes),
/// and subtle slips. The first quick model falsely flagged simple correct algebra, so these target that failure.
const hardPages = <EvalPage>[
  // ---- correct (20) ----
  EvalPage('Algebra', 'Solve 3x - 5 = 10\n3x = 10 + 5\n3x = 15\nx = 5'),
  EvalPage('Algebra', 'Solve 2x + 7 = 1\n2x = 1 - 7\n2x = -6\nx = -3'),
  EvalPage('Algebra', 'Solve 4x - 2 = 6\n4x = 8\nx = 2'),
  EvalPage('Algebra', 'Solve 5 - 2x = 11\n-2x = 6\nx = -3'),
  EvalPage('Algebra', 'Solve x/3 + 2 = 5\nx/3 = 3\nx = 9'),
  EvalPage('Algebra', 'Expand (x + 2)(x - 3) = x^2 - 3x + 2x - 6 = x^2 - x - 6'),
  EvalPage('Algebra', 'Factor x^2 - 9 = (x - 3)(x + 3)'),
  EvalPage('Algebra', 'Solve 3(x - 2) = 12\nx - 2 = 4\nx = 6'),
  EvalPage('Fractions', '1/2 + 1/3 = 3/6 + 2/6 = 5/6'),
  EvalPage('Fractions', '2/3 * 3/4 = 6/12 = 1/2'),
  EvalPage('Percent', '20% of 150 = 0.2 * 150 = 30\n150 - 30 = 120'),
  EvalPage('Arithmetic', '(-3) * (-4) = 12\n(-3) + (-4) = -7\n5 - (-2) = 7'),
  EvalPage('Exponents', '2^3 * 2^4 = 2^7 = 128\n(2^3)^2 = 2^6 = 64'),
  EvalPage('Derivatives', 'd/dx (3x^2 + 2x) = 6x + 2\nAt x = 1 the slope is 8.'),
  EvalPage('Derivatives', 'd/dx (x^2 * x^3) = d/dx x^5 = 5x^4'),
  EvalPage('Probability', 'Two fair coins: P(two heads) = 1/2 * 1/2 = 1/4\nP(at least one head) = 1 - 1/4 = 3/4'),
  EvalPage('Mean', 'Data 2, 4, 6, 8. Sum = 20, mean = 20 / 4 = 5.'),
  EvalPage('Rough notes', 'prod rule?? (uv)\' = u\'v + uv\' i think. check on tue. need examples'),
  EvalPage('Rough notes', 'Idea: step size matters. too big = overshoots, too small = slow. (from lecture 3)'),
  EvalPage('Unfinished', 'Solve 6x + 4 = 28\n6x = 24\nx ='),
  // ---- one subtle slip each (10) ----
  EvalPage('Algebra', 'Solve 3x - 5 = 10\n3x = 10 - 5\nx = 5/3', slip: '3x = 10 - 5'),
  EvalPage('Algebra', 'Solve 2x + 7 = 1\n2x = -6\nx = 3', slip: 'x = 3'),
  EvalPage('Algebra', 'Expand (x + 2)(x - 3) = x^2 - 3x + 2x + 6', slip: '+ 6'),
  EvalPage('Fractions', '1/2 + 1/3 = 2/5', slip: '2/5'),
  EvalPage('Percent', '20% of 150 = 0.2 * 150 = 3', slip: '= 3'),
  EvalPage('Arithmetic', '(-3) * (-4) = -12', slip: '-12'),
  EvalPage('Exponents', '2^3 * 2^4 = 2^12', slip: '2^12'),
  EvalPage('Derivatives', 'd/dx (3x^2 + 2x) = 6x^2 + 2', slip: '6x^2'),
  EvalPage('Probability', 'Two fair coins: P(two heads) = 1/2 + 1/2 = 1', slip: '1/2 + 1/2'),
  EvalPage('Mean', 'Data 2, 4, 6, 8. Sum = 20, mean = 20 / 5 = 4.', slip: '20 / 5'),
];
