///|
/// Sparse Macaulay matrix row represented as `(column_index, num, den)` entries sorted by column.
priv struct MacRow {
  entries : Array[(Int32, Int64, Int64)]
}

///|
fn mac_add_scaled(
  target : MacRow,
  pivot : MacRow,
  scale_n : Int64,
  scale_d : Int64,
) -> MacRow {
  let out : Array[(Int32, Int64, Int64)] = []
  let mut i = 0
  let mut j = 0
  while i < target.entries.length() || j < pivot.entries.length() {
    if i < target.entries.length() &&
      (j >= pivot.entries.length() || target.entries[i].0 < pivot.entries[j].0) {
      out.push(target.entries[i])
      i = i + 1
    } else if j < pivot.entries.length() &&
      (i >= target.entries.length() || pivot.entries[j].0 < target.entries[i].0) {
      let (col, pn, pd) = pivot.entries[j]
      let (sn, sd) = norm_rat(pn * scale_n, pd * scale_d)
      if sn != 0L {
        out.push((col, sn, sd))
      }
      j = j + 1
    } else {
      let (col, tn, td) = target.entries[i]
      let (_, pn, pd) = pivot.entries[j]
      let (sn, sd) = norm_rat(pn * scale_n, pd * scale_d)
      let (rn, rd) = norm_rat(tn * sd + sn * td, td * sd)
      if rn != 0L {
        out.push((col, rn, rd))
      }
      i = i + 1
      j = j + 1
    }
  }
  { entries: out, }
}

///|
fn mac_scale_monic(row : MacRow) -> MacRow {
  if row.entries.length() == 0 {
    return row
  }
  let (_, ln, ld) = row.entries[0]
  if ln == 0L {
    return row
  }
  let inv_n = ld
  let inv_d = ln
  let out : Array[(Int32, Int64, Int64)] = []
  for e in row.entries {
    let (nn, dd) = norm_rat(e.1 * inv_n, e.2 * inv_d)
    if nn != 0L {
      out.push((e.0, nn, dd))
    }
  }
  { entries: out, }
}

///|
fn mac_rref(rows_in : Array[MacRow]) -> Array[MacRow] {
  let rows = rows_in.copy()
  let pivots : Map[Int32, MacRow] = Map([])
  for idx = 0; idx < rows.length(); idx = idx + 1 {
    let mut cur = rows[idx]
    while cur.entries.length() > 0 {
      let lead_col = cur.entries[0].0
      match pivots.get(lead_col) {
        Some(piv) => {
          let (_, cn, cd) = cur.entries[0]
          let (_, pn, pd) = piv.entries[0]
          let (sn, sd) = norm_rat(-cn * pd, cd * pn)
          cur = mac_add_scaled(cur, piv, sn, sd)
        }
        None => break
      }
    }
    if cur.entries.length() > 0 {
      let monic = mac_scale_monic(cur)
      let lead_col = monic.entries[0].0
      pivots[lead_col] = monic
    }
  }
  let keys : Array[Int32] = []
  for k, _ in pivots {
    keys.push(k)
  }
  keys.sort_by(fn(a, b) { a.compare(b) })
  let out : Array[MacRow] = []
  for k in keys {
    out.push(pivots[k])
  }
  out
}

///|
fn mul_monomial(p : Poly, mon : Map[String, Int32]) -> Poly {
  let out : Array[Term] = []
  for t in p.terms {
    let p_map : Map[String, Int32] = Map([])
    for k, v in t.powers {
      if v != 0 {
        p_map[k] = v
      }
    }
    for k, v in mon {
      if v != 0 {
        p_map[k] = p_map.get(k).unwrap_or(0) + v
      }
    }
    out.push({ num: t.num, den: t.den, powers: p_map, })
  }
  Poly::from_terms(out)
}

///|
fn lcm_monomials(
  a : Term,
  b : Term,
  vars : Array[String],
) -> Map[String, Int32] {
  let lcm : Map[String, Int32] = Map([])
  for v in vars {
    let ea = a.powers.get(v).unwrap_or(0)
    let eb = b.powers.get(v).unwrap_or(0)
    let m = if ea >= eb { ea } else { eb }
    if m > 0 {
      lcm[v] = m
    }
  }
  lcm
}

///|
fn coprime_lm(a : Term, b : Term, vars : Array[String]) -> Bool {
  for v in vars {
    let ea = a.powers.get(v).unwrap_or(0)
    let eb = b.powers.get(v).unwrap_or(0)
    if ea > 0 && eb > 0 {
      return false
    }
  }
  true
}

///|
/// Symbolic preprocessing + sparse Macaulay matrix reduction step of Faugère's F4 algorithm.
pub fn f4_macaulay_step(
  pairs : Array[(Poly, Poly)],
  basis : Array[Poly],
  vars : Array[String],
  order : MonomialOrder,
) -> Array[Poly] {
  let work_polys : Array[Poly] = []
  let seen_rows : Map[String, Bool] = Map([])
  let push_poly = fn(p : Poly) -> Unit {
    if p.is_zero() {
      return
    }
    let key = p.terms
      .map(fn(t) { "\{t.num}/\{t.den}:" + term_key(t.powers) })
      .join("+")
    if !seen_rows.get(key).unwrap_or(false) {
      seen_rows[key] = true
      work_polys.push(p)
    }
  }
  for pair in pairs {
    match
      (
        leading_term_ord(pair.0, vars, order),
        leading_term_ord(pair.1, vars, order),
      ) {
      (Some(lt0), Some(lt1)) => {
        let lcm = lcm_monomials(lt0, lt1, vars)
        let m0 : Map[String, Int32] = Map([])
        let m1 : Map[String, Int32] = Map([])
        for v, e in lcm {
          let d0 = e - lt0.powers.get(v).unwrap_or(0)
          let d1 = e - lt1.powers.get(v).unwrap_or(0)
          if d0 > 0 {
            m0[v] = d0
          }
          if d1 > 0 {
            m1[v] = d1
          }
        }
        push_poly(mul_monomial(pair.0, m0))
        push_poly(mul_monomial(pair.1, m1))
      }
      _ => ()
    }
  }
  if work_polys.length() == 0 {
    return []
  }
  // Collect all monomials and add reducer rows from `basis` (symbolic preprocessing).
  let all_mons : Map[String, Term] = Map([])
  let done_mons : Map[String, Bool] = Map([])
  let add_mons = fn(p : Poly) -> Unit {
    for t in p.terms {
      let mk = term_key(t.powers)
      if !all_mons.contains(mk) {
        all_mons[mk] = { num: 1L, den: 1L, powers: t.powers, }
      }
    }
  }
  for p in work_polys {
    add_mons(p)
  }
  let mut added = true
  let mut rounds = 0
  while added && rounds < 32 {
    added = false
    rounds = rounds + 1
    let keys : Array[String] = []
    for k, _ in all_mons {
      if !done_mons.get(k).unwrap_or(false) {
        keys.push(k)
      }
    }
    for k in keys {
      done_mons[k] = true
      let mon_t = all_mons[k]
      for b in basis {
        if leading_term_ord(b, vars, order) is Some(lt_b) {
          if divides(lt_b, mon_t) is Some(q_pows) {
            let red = mul_monomial(b, q_pows)
            push_poly(red)
            add_mons(red)
            added = true
            break
          }
        }
      }
    }
  }
  // Sort monomials descending by `order` to build column mapping.
  let mon_list : Array[Term] = []
  for _, t in all_mons {
    mon_list.push(t)
  }
  mon_list.sort_by(fn(a, b) { cmp_terms(b, a, vars, order) })
  let col_of : Map[String, Int32] = Map([])
  for i = 0; i < mon_list.length(); i = i + 1 {
    col_of[term_key(mon_list[i].powers)] = i
  }
  // Assemble sparse Macaulay rows.
  let mac_rows : Array[MacRow] = []
  for p in work_polys {
    let entries : Array[(Int32, Int64, Int64)] = []
    for t in p.terms {
      if t.num != 0L {
        let col = col_of[term_key(t.powers)]
        entries.push((col, t.num, t.den))
      }
    }
    entries.sort_by(fn(a, b) { a.0.compare(b.0) })
    if entries.length() > 0 {
      mac_rows.push({ entries, })
    }
  }
  let reduced_rows = mac_rref(mac_rows)
  // Collect existing leading monomials in `basis`.
  let existing_lm : Map[String, Bool] = Map([])
  for b in basis {
    if leading_term_ord(b, vars, order) is Some(lt) {
      existing_lm[term_key(lt.powers)] = true
    }
  }
  let new_polys : Array[Poly] = []
  for r in reduced_rows {
    if r.entries.length() == 0 {
      continue
    }
    let lead_col = r.entries[0].0
    let lead_mk = term_key(mon_list[lead_col].powers)
    if existing_lm.get(lead_mk).unwrap_or(false) {
      continue
    }
    let terms : Array[Term] = []
    for e in r.entries {
      terms.push({ num: e.1, den: e.2, powers: mon_list[e.0].powers, })
    }
    let p = make_monic_ord(Poly::from_terms(terms), vars, order)
    if !p.is_zero() {
      new_polys.push(p)
      existing_lm[lead_mk] = true
    }
  }
  new_polys
}
