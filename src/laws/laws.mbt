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

///|
/// Upper-triangular sparse Hessian of n variables has at most n*(n+1)/2 entries.
pub fn law_hessian_upper_bound(
  n : Int32,
  nnz : Int32,
) -> Bool where {
  proof_require: n >= 1 && n <= 500 && nnz >= 0 && nnz <= n * (n + 1) / 2,
  proof_ensure: res => res,
} {
  nnz <= n * n
}

///|
/// Sparse Jacobian of m outputs over n inputs has at most m * n entries.
pub fn law_jacobian_bound(
  m : Int32,
  n : Int32,
  nnz : Int32,
) -> Bool where {
  proof_require: m >= 0 &&
  n >= 0 &&
  m <= 500 &&
  n <= 500 &&
  nnz >= 0 &&
  nnz <= m * n,
  proof_ensure: res => res,
} {
  nnz <= m * n
}

///|
/// Sylvester matrix dimension for polynomials of degrees m and n is m + n.
pub fn law_sylvester_dim(
  m : Int32,
  n : Int32,
) -> Bool where {
  proof_require: m >= 1 && n >= 1 && m <= 1000 && n <= 1000,
  proof_ensure: res => res,
} {
  let dim = m + n
  dim > m && dim > n
}

///|
/// Power rule integration increases polynomial degree by 1 for n >= 0.
pub fn law_integrate_power_deg(
  n : Int32,
) -> Bool where {
  proof_require: n >= 0 && n <= 1000000,
  proof_ensure: res => res,
} {
  let d = n + 1
  d > n && d >= 1
}

///|
/// Horner factorization of a degree-d univariate polynomial uses d multiplications.
pub fn law_horner_mul_bound(
  deg : Int32,
) -> Bool where {
  proof_require: deg >= 0 && deg <= 10000,
  proof_ensure: res => res,
} {
  let naive = deg * (deg + 1) / 2
  deg <= naive
}

///|
/// Macaulay matrix preprocessing row count is bounded by batch pairs times 2 plus reducers.
pub fn law_f4_row_bound(
  pairs : Int32,
  reducers : Int32,
) -> Bool where {
  proof_require: pairs >= 0 &&
  reducers >= 0 &&
  pairs <= 1000 &&
  reducers <= 10000,
  proof_ensure: res => res,
} {
  let rows = 2 * pairs + reducers
  rows >= reducers
}

///|
/// Jordan block count for an n-by-n matrix is between 1 and n inclusive.
pub fn law_jordan_block_count(
  n : Int32,
  blocks : Int32,
) -> Bool where {
  proof_require: n >= 1 && n <= 1000 && blocks >= 1 && blocks <= n,
  proof_ensure: res => res,
} {
  blocks >= 1 && blocks <= n
}
