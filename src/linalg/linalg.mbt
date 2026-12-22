///|
/// Dense row-major matrix of symbolic expressions.
#derive(Eq, Debug)
pub struct SymMat {
  rows : Int32
  cols : Int32
  data : Array[@expr.ExprId]
}

///|
/// Creates a `rows` by `cols` matrix from row-major `data`.
pub fn SymMat::new(
  rows : Int32,
  cols : Int32,
  data : Array[@expr.ExprId],
) -> SymMat {
  { rows, cols, data, }
}

///|
/// Returns the entry at row `r` and column `c`.
pub fn SymMat::at(self : SymMat, r : Int32, c : Int32) -> @expr.ExprId {
  self.data[r * self.cols + c]
}

///|
/// Computes the determinant of a square matrix using the fraction-free Bareiss
/// algorithm when entries are constant rationals, falling back to cofactor
/// expansion for symbolic entries.
pub fn bareiss_det(arena : @expr.SymArena, m : SymMat) -> @expr.ExprId {
  let n = m.rows
  if n == 0 || m.cols != n {
    return arena.int(0L)
  }
  if n == 1 {
    return m.at(0, 0)
  }
  // Check if all entries are rational constants for exact fraction-free Bareiss.
  let mat : Array[Array[(Int64, Int64)]] = []
  let mut all_rat = true
  for r = 0; r < n; r = r + 1 {
    let row : Array[(Int64, Int64)] = []
    for c = 0; c < n; c = c + 1 {
      match arena.node(m.at(r, c)) {
        Rat(num, den) => row.push((num, den))
        _ => {
          all_rat = false
          break
        }
      }
    }
    if !all_rat {
      break
    }
    mat.push(row)
  }
  if all_rat {
    let gcd_local = fn(a : Int64, b : Int64) -> Int64 {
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
    let norm_local = fn(num : Int64, den : Int64) -> (Int64, Int64) {
      if den == 0L {
        return (0L, 1L)
      }
      let s = if den < 0L { -1L } else { 1L }
      let g = gcd_local(num, den)
      (num * s / g, den * s / g)
    }
    let mul_r = fn(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
      norm_local(a.0 * b.0, a.1 * b.1)
    }
    let sub_r = fn(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
      norm_local(a.0 * b.1 - b.0 * a.1, a.1 * b.1)
    }
    let div_r = fn(a : (Int64, Int64), b : (Int64, Int64)) -> (Int64, Int64) {
      norm_local(a.0 * b.1, a.1 * b.0)
    }
    let mut prev_pivot = (1L, 1L)
    let mut sign = 1L
    for k = 0; k < n - 1; k = k + 1 {
      if mat[k][k].0 == 0L {
        let mut swap = -1
        for r = k + 1; r < n; r = r + 1 {
          if mat[r][k].0 != 0L {
            swap = r
            break
          }
        }
        if swap < 0 {
          return arena.int(0L)
        }
        let tmp = mat[k]
        mat[k] = mat[swap]
        mat[swap] = tmp
        sign = -sign
      }
      let piv = mat[k][k]
      for i = k + 1; i < n; i = i + 1 {
        for j = k + 1; j < n; j = j + 1 {
          let num = sub_r(mul_r(piv, mat[i][j]), mul_r(mat[i][k], mat[k][j]))
          mat[i][j] = div_r(num, prev_pivot)
        }
        mat[i][k] = (0L, 1L)
      }
      prev_pivot = piv
    }
    let final_v = mat[n - 1][n - 1]
    return arena.rat(sign * final_v.0, final_v.1)
  }
  // Symbolic fallback: cofactor expansion.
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
    let sub_det = bareiss_det(arena, SymMat::new(n - 1, n - 1, minor_data))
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
/// Computes the determinant of a square matrix (delegates to fraction-free `bareiss_det`).
pub fn det(arena : @expr.SymArena, m : SymMat) -> @expr.ExprId {
  bareiss_det(arena, m)
}

///|
fn extract_rat_mat(
  arena : @expr.SymArena,
  m : SymMat,
) -> Array[Array[(Int64, Int64)]]? {
  let out : Array[Array[(Int64, Int64)]] = []
  for r = 0; r < m.rows; r = r + 1 {
    let row : Array[(Int64, Int64)] = []
    for c = 0; c < m.cols; c = c + 1 {
      match arena.node(m.at(r, c)) {
        Rat(n, d) => row.push((n, d))
        _ => return None
      }
    }
    out.push(row)
  }
  Some(out)
}

///|
fn rat_norm(n : Int64, d : Int64) -> (Int64, Int64) {
  if d == 0L {
    return (0L, 1L)
  }
  let s = if d < 0L { -1L } else { 1L }
  let mut x = if n < 0L { -n } else { n }
  let mut y = if d < 0L { -d } else { d }
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  let g = if x == 0L { 1L } else { x }
  (n * s / g, d * s / g)
}

///|
fn pack_rat_mat(
  arena : @expr.SymArena,
  mat : Array[Array[(Int64, Int64)]],
) -> SymMat {
  let rows = mat.length()
  let cols = if rows > 0 { mat[0].length() } else { 0 }
  let data : Array[@expr.ExprId] = []
  for r = 0; r < rows; r = r + 1 {
    for c = 0; c < cols; c = c + 1 {
      data.push(arena.rat(mat[r][c].0, mat[r][c].1))
    }
  }
  SymMat::new(rows, cols, data)
}

///|
fn rref_raw(
  mat_in : Array[Array[(Int64, Int64)]],
) -> (Array[Array[(Int64, Int64)]], Array[Int32]) {
  let rows = mat_in.length()
  if rows == 0 {
    return ([], [])
  }
  let cols = mat_in[0].length()
  let mat = mat_in.map(r => r.copy())
  let pivots : Array[Int32] = []
  let mut pr = 0
  for col = 0; col < cols && pr < rows; col = col + 1 {
    let mut best = -1
    for r = pr; r < rows; r = r + 1 {
      if mat[r][col].0 != 0L {
        best = r
        break
      }
    }
    if best < 0 {
      continue
    }
    if best != pr {
      let tmp = mat[pr]
      mat[pr] = mat[best]
      mat[best] = tmp
    }
    let piv = mat[pr][col]
    for c = col; c < cols; c = c + 1 {
      mat[pr][c] = rat_norm(mat[pr][c].0 * piv.1, mat[pr][c].1 * piv.0)
    }
    for r = 0; r < rows; r = r + 1 {
      if r != pr && mat[r][col].0 != 0L {
        let fac = mat[r][col]
        for c = col; c < cols; c = c + 1 {
          let mul = rat_norm(fac.0 * mat[pr][c].0, fac.1 * mat[pr][c].1)
          mat[r][c] = rat_norm(
            mat[r][c].0 * mul.1 - mul.0 * mat[r][c].1,
            mat[r][c].1 * mul.1,
          )
        }
      }
    }
    pivots.push(col)
    pr = pr + 1
  }
  (mat, pivots)
}

///|
/// Compute the exact Reduced Row Echelon Form (RREF) and pivot column indices of a rational matrix.
pub fn rref(arena : @expr.SymArena, m : SymMat) -> (SymMat, Array[Int32])? {
  guard extract_rat_mat(arena, m) is Some(raw) else { return None }
  let (red, pivs) = rref_raw(raw)
  Some((pack_rat_mat(arena, red), pivs))
}

///|
/// Solve an exact rational linear system `A * x = b` via Gauss-Jordan elimination,
/// returning `None` if singular or inconsistent.
pub fn solve_linear(
  arena : @expr.SymArena,
  a : SymMat,
  b : Array[@expr.ExprId],
) -> Array[@expr.ExprId]? {
  let n = a.rows
  if a.cols != n || b.length() != n {
    return None
  }
  guard extract_rat_mat(arena, a) is Some(raw_a) else { return None }
  let aug : Array[Array[(Int64, Int64)]] = []
  for r = 0; r < n; r = r + 1 {
    let row = raw_a[r].copy()
    match arena.node(b[r]) {
      Rat(num, den) => row.push((num, den))
      _ => return None
    }
    aug.push(row)
  }
  let (red, pivs) = rref_raw(aug)
  if pivs.length() < n {
    return None
  }
  let sol : Array[@expr.ExprId] = []
  for r = 0; r < n; r = r + 1 {
    sol.push(arena.rat(red[r][n].0, red[r][n].1))
  }
  Some(sol)
}

///|
/// Compute the exact inverse `A^(-1)` of a square rational matrix via Gauss-Jordan elimination.
pub fn inv(arena : @expr.SymArena, m : SymMat) -> SymMat? {
  let n = m.rows
  if n == 0 || m.cols != n {
    return None
  }
  guard extract_rat_mat(arena, m) is Some(raw) else { return None }
  let aug : Array[Array[(Int64, Int64)]] = []
  for r = 0; r < n; r = r + 1 {
    let row = raw[r].copy()
    for c = 0; c < n; c = c + 1 {
      row.push(if r == c { (1L, 1L) } else { (0L, 1L) })
    }
    aug.push(row)
  }
  let (red, pivs) = rref_raw(aug)
  if pivs.length() < n {
    return None
  }
  for r = 0; r < n; r = r + 1 {
    if pivs[r] != r {
      return None
    }
  }
  let inv_mat : Array[Array[(Int64, Int64)]] = []
  for r = 0; r < n; r = r + 1 {
    let row : Array[(Int64, Int64)] = []
    for c = 0; c < n; c = c + 1 {
      row.push(red[r][n + c])
    }
    inv_mat.push(row)
  }
  Some(pack_rat_mat(arena, inv_mat))
}

///|
/// Compute a basis for the exact right nullspace `{v : A * v = 0}` of a rational matrix.
pub fn nullspace(
  arena : @expr.SymArena,
  m : SymMat,
) -> Array[Array[@expr.ExprId]] {
  guard extract_rat_mat(arena, m) is Some(raw) else { return [] }
  let n = m.cols
  let (red, pivs) = rref_raw(raw)
  let basis : Array[Array[@expr.ExprId]] = []
  for free = 0; free < n; free = free + 1 {
    if pivs.contains(free) {
      continue
    }
    let vec : Array[@expr.ExprId] = Array::make(n, arena.int(0L))
    vec[free] = arena.int(1L)
    for r = 0; r < pivs.length(); r = r + 1 {
      let pc = pivs[r]
      let entry = red[r][free]
      vec[pc] = arena.rat(-entry.0, entry.1)
    }
    basis.push(vec)
  }
  basis
}

///|
/// Compute closed-form exact eigenvalues for 1x1 and 2x2 rational matrices.
pub fn eigenvalues_exact(arena : @expr.SymArena, m : SymMat) -> Array[Double] {
  let n = m.rows
  if m.cols != n {
    return []
  }
  let eval_entry = fn(r : Int32, c : Int32) -> Double {
    arena.eval(m.at(r, c), Map([]))
  }
  if n == 1 {
    return [eval_entry(0, 0)]
  }
  if n == 2 {
    let a = eval_entry(0, 0)
    let b = eval_entry(0, 1)
    let c = eval_entry(1, 0)
    let d = eval_entry(1, 1)
    let tr = a + d
    let det_v = a * d - b * c
    let disc = tr * tr - 4.0 * det_v
    if disc >= 0.0 {
      let s = disc.sqrt()
      return [(tr + s) * 0.5, (tr - s) * 0.5]
    }
  }
  []
}

///|
/// Computes `det(lambda*I - m)`.
/// 
/// `lambda_var` is the name given to the eigenvalue variable in the result.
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
