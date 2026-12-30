///|
/// Identifier of a node interned in a `SymArena`.
///
/// Equal nodes always receive the same id, so `ExprId` can be compared and
/// hashed directly.
#derive(Eq, Compare, Hash, Debug)
pub(all) struct ExprId {
  id : Int32
}

///|
/// One node of a symbolic expression DAG.
///
/// `Rat` stores exact normalized rationals, `Add` and `Mul` store flattened
/// operand lists, `Pow` stores an integer exponent, and the remaining
/// constructors are unary elementary functions.
#derive(Eq, Debug)
pub(all) enum ExprNode {
  Rat(Int64, Int64)
  Sym(String)
  Add(Array[ExprId])
  Mul(Array[ExprId])
  Pow(ExprId, Int32)
  Sin(ExprId)
  Cos(ExprId)
  Exp(ExprId)
  Ln(ExprId)
  Sinh(ExprId)
  Cosh(ExprId)
  Tanh(ExprId)
  Asin(ExprId)
  Acos(ExprId)
  Atan(ExprId)
  Abs(ExprId)
  Piecewise(Array[(ExprId, ExprId)])
}

///|
/// Hash-consing arena that owns every expression node created through it.
///
/// All operations take `self : SymArena` by value and share the underlying
/// node array, so ids created in one builder call remain valid in later ones.
pub struct SymArena {
  nodes : Array[ExprNode]
}

///|
/// Creates an empty arena.
pub fn SymArena::new() -> SymArena {
  { nodes: [], }
}

///|
fn gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
fn norm_rat(n : Int64, d : Int64) -> (Int64, Int64) {
  if d == 0L {
    return (0L, 1L)
  }
  let sign = if d < 0L { -1L } else { 1L }
  let g = gcd_i64(n, d)
  (n * sign / g, d * sign / g)
}

///|
/// Interns `node` and returns its id.
///
/// Returns an existing id when an equal node is already present.
pub fn SymArena::intern(self : SymArena, node : ExprNode) -> ExprId {
  for i = 0; i < self.nodes.length(); i = i + 1 {
    if self.nodes[i] == node {
      return { id: i, }
    }
  }
  let idx = self.nodes.length()
  self.nodes.push(node)
  { id: idx, }
}

///|
/// Returns the node stored at `id`.
pub fn SymArena::node(self : SymArena, id : ExprId) -> ExprNode {
  self.nodes[id.id]
}

///|
/// Indexes into the arena to retrieve the node stored at `id`.
#alias("_[_]")
pub fn SymArena::at(self : SymArena, id : ExprId) -> ExprNode {
  self.nodes[id.id]
}

///|
/// Returns the integer constant `n`.
pub fn SymArena::int(self : SymArena, n : Int64) -> ExprId {
  self.intern(ExprNode::Rat(n, 1L))
}

///|
/// Returns the rational `n / d` in lowest terms with a positive denominator.
///
/// A zero denominator yields `0/1`.
pub fn SymArena::rat(self : SymArena, n : Int64, d : Int64) -> ExprId {
  let (nn, dd) = norm_rat(n, d)
  self.intern(ExprNode::Rat(nn, dd))
}

///|
/// Returns the symbol named `name`.
pub fn SymArena::sym(self : SymArena, name : String) -> ExprId {
  self.intern(ExprNode::Sym(name))
}

///|
/// Returns `true` when `id` is the rational zero.
pub fn SymArena::is_zero(self : SymArena, id : ExprId) -> Bool {
  match self.node(id) {
    Rat(0L, _) => true
    _ => false
  }
}

///|
/// Returns `true` when `id` is the rational one.
pub fn SymArena::is_one(self : SymArena, id : ExprId) -> Bool {
  match self.node(id) {
    Rat(n, d) => n == d && d != 0L
    _ => false
  }
}
