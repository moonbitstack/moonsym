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
}
