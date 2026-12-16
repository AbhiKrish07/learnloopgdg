/// Evaluation set for the Spotter: 15 correct pages and 15 pages with exactly one planted slip.
/// `slip` is the text the Coach should flag (empty for correct pages).
class EvalPage {
  const EvalPage(this.concept, this.text, {this.slip = ''});
  final String concept, text, slip;
  bool get wrong => slip.isNotEmpty;
}

const evalPages = <EvalPage>[
  // ---- correct pages (should produce no flags) ----
  EvalPage('Chain rule', 'd/dx sin(x^2) = cos(x^2) * 2x'),
  EvalPage('Derivatives', 'd/dx x^3 = 3x^2\nd/dx 5x = 5\nd/dx 7 = 0'),
  EvalPage('Functions', 'f(x) = 2x + 1\nf(3) = 7\nf(0) = 1'),
  EvalPage('Composition', 'If f(x) = x^2 and g(x) = x + 1 then f(g(x)) = (x+1)^2 and g(f(x)) = x^2 + 1.'),
  EvalPage('Gradient descent', 'Update rule: w = w - lr * dL/dw.\nA smaller learning rate takes smaller steps, which is slower but more stable.'),
  EvalPage('Backpropagation', 'Backprop applies the chain rule from the output back to the inputs, multiplying local gradients along each path.'),
  EvalPage('Derivatives', 'Product rule: d/dx (u*v) = u\'v + u v\'.\nExample: d/dx (x * e^x) = e^x + x e^x.'),
  EvalPage('Chain rule', 'd/dx e^(3x) = 3 e^(3x)\nd/dx (2x+1)^4 = 4(2x+1)^3 * 2 = 8(2x+1)^3'),
  EvalPage('Functions', 'Domain of sqrt(x) is x >= 0.\nDomain of 1/x is all x except 0.'),
  EvalPage('Computational graphs', 'For c = a*b: dc/da = b and dc/db = a.\nFor c = a + b: dc/da = 1 and dc/db = 1.'),
  EvalPage('Gradient descent', 'Loss L(w) = (w - 3)^2. dL/dw = 2(w - 3). The minimum is at w = 3.'),
  EvalPage('Derivatives', 'd/dx ln(x) = 1/x for x > 0.\nd/dx cos(x) = -sin(x).'),
  EvalPage('Backpropagation', 'Not sure yet how the bias gradient works, need to check the lecture notes. TODO: redo the example.'),
  EvalPage('Chain rule', 'Let y = sin(u), u = x^2.\ndy/dx = dy/du * du/dx = cos(u) * 2x = 2x cos(x^2).'),
  EvalPage('Composition', 'Composition is not commutative in general: f(g(x)) and g(f(x)) usually differ.'),

  // ---- pages with one planted slip ----
  EvalPage('Chain rule', 'd/dx sin(x^2) = cos(x^2)', slip: 'cos(x^2)'),
  EvalPage('Derivatives', 'd/dx x^3 = 3x\nd/dx 5x = 5', slip: 'd/dx x^3 = 3x'),
  EvalPage('Functions', 'f(x) = 2x + 1\nf(3) = 8', slip: 'f(3) = 8'),
  EvalPage('Composition', 'If f(x) = x^2 and g(x) = x + 1 then f(g(x)) = x^2 + 1.', slip: 'f(g(x)) = x^2 + 1'),
  EvalPage('Gradient descent', 'Update rule: w = w + lr * dL/dw, which moves downhill on the loss.', slip: 'w = w + lr * dL/dw'),
  EvalPage('Backpropagation', 'Backprop sends gradients forwards from the inputs to the loss, one layer at a time.', slip: 'forwards'),
  EvalPage('Derivatives', 'Product rule: d/dx (u*v) = u\' * v\'.', slip: 'u\' * v\''),
  EvalPage('Chain rule', 'd/dx e^(3x) = e^(3x)', slip: 'e^(3x)'),
  EvalPage('Functions', 'Domain of sqrt(x) is all real numbers.', slip: 'all real numbers'),
  EvalPage('Computational graphs', 'For c = a*b: dc/da = a and dc/db = b.', slip: 'dc/da = a'),
  EvalPage('Gradient descent', 'Loss L(w) = (w - 3)^2. dL/dw = (w - 3). The minimum is at w = 3.', slip: 'dL/dw = (w - 3)'),
  EvalPage('Derivatives', 'd/dx ln(x) = x for x > 0.', slip: 'd/dx ln(x) = x'),
  EvalPage('Derivatives', 'd/dx cos(x) = sin(x).', slip: 'd/dx cos(x) = sin(x)'),
  EvalPage('Chain rule', 'd/dx (2x+1)^4 = 4(2x+1)^3', slip: '4(2x+1)^3'),
  EvalPage('Composition', 'Composition is commutative, so f(g(x)) always equals g(f(x)).', slip: 'commutative'),
];
