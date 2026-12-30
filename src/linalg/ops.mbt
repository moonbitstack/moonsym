///|
/// Symbolic matrix arithmetic and adjugate / Cramer solvers for up to 3x3
/// matrices with arbitrary symbolic parameters.
pub fn mat_add(arena : @expr.SymArena, a : SymMat, b : SymMat) -> SymMat? {
  if a.rows != b.rows || a.cols != b.cols {
    return None
  }
  let data : Array[@expr.ExprId] = []
  for i = 0; i < a.data.length(); i = i + 1 {
    data.push(arena.add(a.data[i], b.data[i]))
  }
  Some(SymMat::new(a.rows, a.cols, data))
}

///|
/// Multiplies two compatible symbolic matrices `a * b`.
pub fn mat_mul(arena : @expr.SymArena, a : SymMat, b : SymMat) -> SymMat? {
  if a.cols != b.rows {
    return None
  }
  let data : Array[@expr.ExprId] = []
  for r = 0; r < a.rows; r = r + 1 {
    for c = 0; c < b.cols; c = c + 1 {
      let mut acc = arena.int(0L)
      for k = 0; k < a.cols; k = k + 1 {
        acc = arena.add(acc, arena.mul(a.at(r, k), b.at(k, c)))
      }
      data.push(acc)
    }
  }
  Some(SymMat::new(a.rows, b.cols, data))
}

///|
/// Returns the transpose of `m`.
pub fn mat_transpose(m : SymMat) -> SymMat {
  let data : Array[@expr.ExprId] = []
  for c = 0; c < m.cols; c = c + 1 {
    for r = 0; r < m.rows; r = r + 1 {
      data.push(m.at(r, c))
    }
  }
  SymMat::new(m.cols, m.rows, data)
}

///|
/// Returns the trace (sum of main diagonal entries) of a square matrix.
pub fn mat_trace(arena : @expr.SymArena, m : SymMat) -> @expr.ExprId {
  let n = if m.rows < m.cols { m.rows } else { m.cols }
  let mut acc = arena.int(0L)
  for i = 0; i < n; i = i + 1 {
    acc = arena.add(acc, m.at(i, i))
  }
  acc
}

///|
/// Computes the cofactor matrix of a square symbolic matrix `m`.
fn cofactor_mat(arena : @expr.SymArena, m : SymMat) -> SymMat {
  let n = m.rows
  let data : Array[@expr.ExprId] = []
  for r = 0; r < n; r = r + 1 {
    for c = 0; c < n; c = c + 1 {
      let minor : Array[@expr.ExprId] = []
      for rr = 0; rr < n; rr = rr + 1 {
        if rr == r {
          continue
        }
        for cc = 0; cc < n; cc = cc + 1 {
          if cc == c {
            continue
          }
          minor.push(m.at(rr, cc))
        }
      }
      let d = det(arena, SymMat::new(n - 1, n - 1, minor))
      if (r + c) % 2 == 0 {
        data.push(d)
      } else {
        data.push(arena.mul(arena.int(-1L), d))
      }
    }
  }
  SymMat::new(n, n, data)
}

///|
/// Computes the symbolic inverse `A^(-1) = adj(A) / det(A)` for any square
/// symbolic matrix of dimension `n >= 1` (handles symbolic parameters).
pub fn inv_sym(arena : @expr.SymArena, m : SymMat) -> SymMat? {
  let n = m.rows
  if n == 0 || m.cols != n {
    return None
  }
  if inv(arena, m) is Some(res) {
    return Some(res)
  }
  let d = det(arena, m)
  if arena.is_zero(arena.simplify(d)) {
    return None
  }
  let inv_d = arena.pow(d, -1)
  let adj = mat_transpose(cofactor_mat(arena, m))
  let data = adj.data.map(fn(e) { arena.mul(e, inv_d) })
  Some(SymMat::new(n, n, data))
}

///|
/// Solves a symbolic linear system `A * x = b` via Cramer's rule when `A` or `b`
/// contains symbolic parameters (uses exact rational elimination when constant).
pub fn solve_linear_sym(
  arena : @expr.SymArena,
  a : SymMat,
  b : Array[@expr.ExprId],
) -> Array[@expr.ExprId]? {
  let n = a.rows
  if n == 0 || a.cols != n || b.length() != n {
    return None
  }
  if solve_linear(arena, a, b) is Some(res) {
    return Some(res)
  }
  let d = det(arena, a)
  if arena.is_zero(arena.simplify(d)) {
    return None
  }
  let inv_d = arena.pow(d, -1)
  let sol : Array[@expr.ExprId] = []
  for col = 0; col < n; col = col + 1 {
    let data = a.data.copy()
    for r = 0; r < n; r = r + 1 {
      data[r * n + col] = b[r]
    }
    let dc = det(arena, SymMat::new(n, n, data))
    sol.push(arena.mul(dc, inv_d))
  }
  Some(sol)
}
