///|
fn trim_text(text : String) -> String {
  text.trim().to_owned()
}

///|
fn split_by(text : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for c in text.to_array() {
    if c == sep {
      out.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c)
    }
  }
  out.push(buf.to_string())
  out
}

///|
fn split_list(text : String) -> Array[String] {
  let out : Array[String] = []
  for item in split_by(text, ',') {
    let t = trim_text(item)
    if t != "" {
      out.push(t)
    }
  }
  out
}

///|
fn parse_int_text(text : String) -> Int32? {
  let s = trim_text(text)
  let cs = s.to_array()
  if cs.length() == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1
  if cs[0] == '-' || cs[0] == '+' {
    if cs[0] == '-' {
      sign = -1
    }
    i = 1
  }
  let mut value = 0
  let mut digits = 0
  while i < cs.length() {
    let c = cs[i]
    if c >= '0' && c <= '9' {
      value = value * 10 + (c.to_int() - 48)
      digits = digits + 1
      i = i + 1
    } else {
      return None
    }
  }
  if digits == 0 {
    None
  } else {
    Some(sign * value)
  }
}

///|
fn parse_double_text(text : String) -> Double? {
  let s = trim_text(text)
  let cs = s.to_array()
  if cs.length() == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1.0
  if cs[0] == '-' || cs[0] == '+' {
    if cs[0] == '-' {
      sign = -1.0
    }
    i = 1
  }
  let mut int_part = 0.0
  let mut digits = 0
  while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
    int_part = int_part * 10.0 + (cs[i].to_int() - 48).to_double()
    digits = digits + 1
    i = i + 1
  }
  let mut frac = 0.0
  let mut scale = 1.0
  if i < cs.length() && cs[i] == '.' {
    i = i + 1
    while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
      frac = frac * 10.0 + (cs[i].to_int() - 48).to_double()
      scale = scale * 10.0
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 || i != cs.length() {
    None
  } else {
    Some(sign * (int_part + frac / scale))
  }
}
