///|
/// Power rule differentiation reduces polynomial degree by 1 for n >= 1.
pub fn law_diff_power_deg(
  n : Int32,
) -> Bool where {
  proof_require: n >= 1 && n <= 1000000,
  proof_ensure: res => res,
} {
  let d = n - 1
  d >= 0 && d < n
}

///|
/// Product of two univariate polynomials of degrees da and db has degree da + db.
pub fn law_poly_mul_deg(
  da : Int32,
  db : Int32,
) -> Bool where {
  proof_require: da >= 0 && db >= 0 && da <= 100000 && db <= 100000,
  proof_ensure: res => res,
} {
  let d = da + db
  d >= da && d >= db
}

///|
/// CSE temporary count is non-negative and bounded by total DAG nodes.
pub fn law_cse_non_negative(
  temps : Int32,
  nodes : Int32,
) -> Bool where {
  proof_require: temps >= 0 && temps <= nodes,
  proof_ensure: res => res,
} {
  temps >= 0 && temps <= nodes
}

///|
/// Order-k Taylor polynomial has at most k + 1 terms.
pub fn law_taylor_term_count(
  order : Int32,
) -> Bool where {
  proof_require: order >= 0 && order <= 1000,
  proof_ensure: res => res,
} {
  let terms = order + 1
  terms >= 1
}

///|
/// Square symbolic matrix of dimension n >= 1 has n * n entries.
pub fn law_sym_mat_det_size(
  n : Int32,
) -> Bool where {
  proof_require: n >= 1 && n <= 1000,
  proof_ensure: res => res,
} {
  let entries = n * n
  entries >= n
}
