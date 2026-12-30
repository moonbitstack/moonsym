///|
test "laws hold across their documented domains" {
  assert_true(@laws.law_diff_power_deg(1))
  assert_true(@laws.law_diff_power_deg(2))
  assert_true(@laws.law_diff_power_deg(1000000))

  assert_true(@laws.law_poly_mul_deg(0, 0))
  assert_true(@laws.law_poly_mul_deg(1, 0))
  assert_true(@laws.law_poly_mul_deg(3, 4))
  assert_true(@laws.law_poly_mul_deg(100000, 100000))

  assert_true(@laws.law_cse_non_negative(0, 0))
  assert_true(@laws.law_cse_non_negative(5, 5))
  assert_true(@laws.law_cse_non_negative(3, 10))

  assert_true(@laws.law_taylor_term_count(0))
  assert_true(@laws.law_taylor_term_count(1))
  assert_true(@laws.law_taylor_term_count(1000))

  assert_true(@laws.law_sym_mat_det_size(1))
  assert_true(@laws.law_sym_mat_det_size(2))
  assert_true(@laws.law_sym_mat_det_size(1000))

  assert_true(@laws.law_hessian_upper_bound(1, 1))
  assert_true(@laws.law_hessian_upper_bound(4, 10))
  assert_true(@laws.law_jacobian_bound(3, 4, 12))
  assert_true(@laws.law_sylvester_dim(2, 3))
  assert_true(@laws.law_integrate_power_deg(0))
  assert_true(@laws.law_integrate_power_deg(5))
  assert_true(@laws.law_horner_mul_bound(0))
  assert_true(@laws.law_horner_mul_bound(6))
  assert_true(@laws.law_f4_row_bound(4, 10))
  assert_true(@laws.law_jordan_block_count(3, 2))
}
