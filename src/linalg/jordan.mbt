///|
/// Jordan canonical decomposition `A = P * J * P^(-1)`.
#derive(Eq, Debug)
pub(all) struct JordanForm {
  p : SymMat
  j : SymMat
}

///|
/// Compute closed-form exact eigenvalues for 1x1 and 2x2 matrices.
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

///|
/// Computes the characteristic polynomial `det(lambda*I - m)` using the
/// division-free Berkowitz / Samuelson-Berkowitz recurrence, returning a
/// symbolic polynomial expression in `lambda_var`.
pub fn char_poly_berkowitz(
  arena : @expr.SymArena,
  m : SymMat,
  lambda_var : String,
) -> @expr.ExprId {
  let n = m.rows
  if n == 0 || m.cols != n {
    return arena.int(1L)
  }
  if n == 1 {
    return arena.sub(arena.sym(lambda_var), m.at(0, 0))
  }
  // Start with 1x1 trailing principal submatrix.
  let mut coeffs : Array[@expr.ExprId] = [
    arena.int(1L),
    arena.mul(arena.int(-1L), m.at(n - 1, n - 1)),
  ]
  for k = n - 2; k >= 0; k = k - 1 {
    let a = m.at(k, k)
    let sub_n = n - 1 - k
    // Row vector R = m[k, k+1..n], Col vector S = m[k+1..n, k]
    // Compute R * A^p * S for p = 0 .. sub_n - 1
    let mut vec_s : Array[@expr.ExprId] = []
    for i = 0; i < sub_n; i = i + 1 {
      vec_s.push(m.at(k + 1 + i, k))
    }
    let t_vec : Array[@expr.ExprId] = [
      arena.int(1L),
      arena.mul(arena.int(-1L), a),
    ]
    for _p = 0; _p < sub_n; _p = _p + 1 {
      let mut dot = arena.int(0L)
      for j = 0; j < sub_n; j = j + 1 {
        dot = arena.add(dot, arena.mul(m.at(k, k + 1 + j), vec_s[j]))
      }
      t_vec.push(arena.mul(arena.int(-1L), dot))
      // Advance vec_s = A * vec_s
      let next_s : Array[@expr.ExprId] = []
      for i = 0; i < sub_n; i = i + 1 {
        let mut s = arena.int(0L)
        for j = 0; j < sub_n; j = j + 1 {
          s = arena.add(s, arena.mul(m.at(k + 1 + i, k + 1 + j), vec_s[j]))
        }
        next_s.push(s)
      }
      vec_s = next_s
    }
    // Toeplitz multiply t_vec * coeffs
    let new_len = coeffs.length() + 1
    let next_c : Array[@expr.ExprId] = []
    for r = 0; r < new_len; r = r + 1 {
      let mut acc = arena.int(0L)
      for c = 0; c < coeffs.length(); c = c + 1 {
        if r >= c && r - c < t_vec.length() {
          acc = arena.add(acc, arena.mul(t_vec[r - c], coeffs[c]))
        }
      }
      next_c.push(acc)
    }
    coeffs = next_c
  }
  let lam = arena.sym(lambda_var)
  let mut poly = arena.int(0L)
  for i = 0; i < coeffs.length(); i = i + 1 {
    let power = coeffs.length() - 1 - i
    let term = if power == 0 {
      coeffs[i]
    } else {
      arena.mul(coeffs[i], arena.pow(lam, power))
    }
    poly = arena.add(poly, term)
  }
  poly
}

///|
/// Computes the Jordan canonical form `(P, J)` satisfying `A = P * J * P^(-1)`
/// for 1x1 and 2x2 rational matrices with real rational eigenvalues.
pub fn jordan_form(arena : @expr.SymArena, m : SymMat) -> JordanForm? {
  let n = m.rows
  if m.cols != n || n == 0 || n > 2 {
    return None
  }
  if n == 1 {
    return Some({
      p: SymMat::new(1, 1, [arena.int(1L)]),
      j: SymMat::new(1, 1, [m.at(0, 0)]),
    })
  }
  guard extract_rat_mat(arena, m) is Some(raw) else { return None }
  let evs = eigenvalues_exact(arena, m)
  if evs.length() < 2 {
    return None
  }
  let to_rat_expr = fn(v : Double) -> @expr.ExprId {
    if (v - v.round()).abs() < 1.0e-10 {
      arena.int(v.round().to_int64())
    } else {
      arena.rat((v * 1000000.0).round().to_int64(), 1000000L)
    }
  }
  let l1 = evs[0]
  let l2 = evs[1]
  let is_repeated = (l1 - l2).abs() < 1.0e-10
  if is_repeated {
    let is_scalar = raw[0][1].0 == 0L &&
      raw[1][0].0 == 0L &&
      raw[0][0].0 * raw[1][1].1 == raw[1][1].0 * raw[0][0].1
    let lam = to_rat_expr(l1)
    if is_scalar {
      return Some({
        p: SymMat::new(2, 2, [
          arena.int(1L),
          arena.int(0L),
          arena.int(0L),
          arena.int(1L),
        ]),
        j: SymMat::new(2, 2, [lam, arena.int(0L), arena.int(0L), lam]),
      })
    }
    let shifted = SymMat::new(2, 2, [
      arena.sub(m.at(0, 0), lam),
      m.at(0, 1),
      m.at(1, 0),
      arena.sub(m.at(1, 1), lam),
    ])
    let ns = nullspace(arena, shifted)
    if ns.length() == 0 {
      return None
    }
    let v1 = ns[0]
    let cand1 = [arena.int(1L), arena.int(0L)]
    let det_c1 = arena.eval(
      arena.sub(arena.mul(v1[0], cand1[1]), arena.mul(v1[1], cand1[0])),
      Map([]),
    )
    let w = if det_c1.abs() > 1.0e-9 {
      cand1
    } else {
      [arena.int(0L), arena.int(1L)]
    }
    let n_w0 = arena.add(
      arena.mul(shifted.at(0, 0), w[0]),
      arena.mul(shifted.at(0, 1), w[1]),
    )
    let n_w1 = arena.add(
      arena.mul(shifted.at(1, 0), w[0]),
      arena.mul(shifted.at(1, 1), w[1]),
    )
    return Some({
      p: SymMat::new(2, 2, [n_w0, w[0], n_w1, w[1]]),
      j: SymMat::new(2, 2, [lam, arena.int(1L), arena.int(0L), lam]),
    })
  }
  // Distinct eigenvalues: diagonalize with eigenvectors.
  let lam1 = to_rat_expr(l1)
  let lam2 = to_rat_expr(l2)
  let s1 = SymMat::new(2, 2, [
    arena.sub(m.at(0, 0), lam1),
    m.at(0, 1),
    m.at(1, 0),
    arena.sub(m.at(1, 1), lam1),
  ])
  let s2 = SymMat::new(2, 2, [
    arena.sub(m.at(0, 0), lam2),
    m.at(0, 1),
    m.at(1, 0),
    arena.sub(m.at(1, 1), lam2),
  ])
  let ns1 = nullspace(arena, s1)
  let ns2 = nullspace(arena, s2)
  if ns1.length() == 0 || ns2.length() == 0 {
    return None
  }
  Some({
    p: SymMat::new(2, 2, [ns1[0][0], ns2[0][0], ns1[0][1], ns2[0][1]]),
    j: SymMat::new(2, 2, [lam1, arena.int(0L), arena.int(0L), lam2]),
  })
}
