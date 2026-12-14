///|
#derive(Eq, Debug)
pub struct SymMat {
  rows : Int32
  cols : Int32
  data : Array[@expr.ExprId]
}

///|
pub fn SymMat::new(
  rows : Int32,
  cols : Int32,
  data : Array[@expr.ExprId],
) -> SymMat {
  { rows, cols, data, }
}

///|
pub fn SymMat::at(self : SymMat, r : Int32, c : Int32) -> @expr.ExprId {
  self.data[r * self.cols + c]
}

///|
pub fn det(arena : @expr.SymArena, m : SymMat) -> @expr.ExprId {
  let n = m.rows
  if n == 0 || m.cols != n {
    return arena.int(0L)
  }
  if n == 1 {
    return m.at(0, 0)
  }
  if n == 2 {
    return arena.sub(
      arena.mul(m.at(0, 0), m.at(1, 1)),
      arena.mul(m.at(0, 1), m.at(1, 0)),
    )
  }
  let mut acc = arena.int(0L)
  for c = 0; c < n; c = c + 1 {
    let minor_data : Array[@expr.ExprId] = []
    for r = 1; r < n; r = r + 1 {
      for cc = 0; cc < n; cc = cc + 1 {
        if cc != c {
          minor_data.push(m.at(r, cc))
        }
      }
    }
    let sub_det = det(arena, SymMat::new(n - 1, n - 1, minor_data))
    let term = arena.mul(m.at(0, c), sub_det)
    if c % 2 == 0 {
      acc = arena.add(acc, term)
    } else {
      acc = arena.sub(acc, term)
    }
  }
  acc
}

///|
pub fn char_poly(
  arena : @expr.SymArena,
  m : SymMat,
  lambda_var : String,
) -> @expr.ExprId {
  let n = m.rows
  let lam = arena.sym(lambda_var)
  let shifted : Array[@expr.ExprId] = []
  for r = 0; r < n; r = r + 1 {
    for c = 0; c < n; c = c + 1 {
      if r == c {
        shifted.push(arena.sub(lam, m.at(r, c)))
      } else {
        shifted.push(arena.mul(arena.int(-1L), m.at(r, c)))
      }
    }
  }
  det(arena, SymMat::new(n, n, shifted))
}
